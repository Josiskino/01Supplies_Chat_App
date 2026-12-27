package com.zeroonesupplies.chat

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.nio.ByteOrder
import java.util.concurrent.CancellationException
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** Android transcription never opens the microphone. The only network operation
 * is an independently consented download of a fixed, public language model. */
internal class VoiceFileTranscriber(private val app: Context) : MethodChannel.MethodCallHandler {
    private val handler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val models by lazy { File(app.noBackupFilesDir, "voice-models") }
    private var active: Job? = null

    fun install(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.zeroonesupplies.chat/voice-transcription")
            .setMethodCallHandler(this)
    }

    private class Job(val id: String) {
        val cancelled = AtomicBoolean(false)
        val startedAt = SystemClock.elapsedRealtime()
        fun checkActive() {
            if (cancelled.get() || SystemClock.elapsedRealtime() - startedAt > 240_000) {
                throw CancellationException()
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        if (call.method == "cancel") {
            active?.takeIf { it.id == id }?.cancelled?.set(true)
            result.success(null)
            return
        }
        val model = VoiceModel.forLanguage(call.argument("language"))
        when (call.method) {
            "available" -> result.success(model != null && Build.SUPPORTED_ABIS.any {
                it in setOf("arm64-v8a", "armeabi-v7a", "x86", "x86_64")
            })
            "installed" -> result.success(model?.ready(models) == true)
            "download", "transcribe" -> {
                if (id == null || model == null || active != null) {
                    result.error("unavailable", null, null)
                    return
                }
                val job = Job(id)
                active = job
                worker.execute {
                    val response: Any? = try {
                        if (call.method == "download") {
                            model.install(models, job::checkActive)
                            model.ready(models)
                        } else {
                            require(model.ready(models))
                            val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                            require(file.path.startsWith(app.cacheDir.canonicalPath + File.separator))
                            require(file.isFile && file.length() in 1L..(48L * 1024 * 1024))
                            job.checkActive()
                            Model(File(models, model.name).path).use {
                                transcribe(file, it, job)
                            }
                        }
                    } catch (_: Exception) {
                        null
                    } catch (_: LinkageError) {
                        // A broken or missing ABI must never take down chat.
                        null
                    }
                    handler.post {
                        active = null
                        result.success(if (job.cancelled.get()) null else response)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun transcribe(file: File, model: Model, job: Job): String {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(file.path)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }
            val format = extractor.getTrackFormat(track)
            if (format.containsKey(MediaFormat.KEY_DURATION)) {
                require(format.getLong(MediaFormat.KEY_DURATION) <= MAX_AUDIO_US)
            }
            extractor.selectTrack(track)
            val decoder = MediaCodec.createDecoderByType(requireNotNull(format.getString(MediaFormat.KEY_MIME)))
            try {
                decoder.configure(format, null, null, 0)
                decoder.start()
                return readFrames(decoder, extractor, model, job)
            } finally {
                decoder.release()
            }
        } finally {
            extractor.release()
        }
    }

    private fun readFrames(
        decoder: MediaCodec,
        extractor: MediaExtractor,
        model: Model,
        job: Job,
    ): String {
        val text = StringBuilder()
        fun append(json: String) {
            val phrase = JSONObject(json).optString("text").trim()
            if (phrase.isNotEmpty()) {
                if (text.isNotEmpty()) text.append(' ')
                text.append(phrase)
            }
        }
        val info = MediaCodec.BufferInfo()
        var inputEnded = false
        var recognizer: Recognizer? = null
        var recognizerRate = 0
        var decodedFrames = 0L
        try {
            while (true) {
                job.checkActive()
                if (!inputEnded) {
                    val index = decoder.dequeueInputBuffer(10_000)
                    if (index >= 0) {
                        val buffer = requireNotNull(decoder.getInputBuffer(index))
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) {
                            decoder.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputEnded = true
                        } else {
                            require(extractor.sampleTime <= MAX_AUDIO_US)
                            decoder.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val index = decoder.dequeueOutputBuffer(info, 10_000)
                if (index < 0) continue
                try {
                    if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                        val output = decoder.getOutputFormat(index)
                        val rate = output.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        val channels = output.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        require(rate in 8000..96000 && channels in 1..8)
                        val encoding = if (output.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            output.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        } else AudioFormat.ENCODING_PCM_16BIT
                        require(encoding == AudioFormat.ENCODING_PCM_16BIT ||
                            encoding == AudioFormat.ENCODING_PCM_FLOAT)
                        val pcm = requireNotNull(decoder.getOutputBuffer(index)).order(ByteOrder.nativeOrder())
                        val width = if (encoding == AudioFormat.ENCODING_PCM_FLOAT) 4 else 2
                        val frames = pcm.remaining() / (width * channels)
                        decodedFrames += frames
                        require(decodedFrames * 1_000_000 <= rate * MAX_AUDIO_US)
                        // Both models downsample natively. Duplicate low-rate telephony samples
                        // first, since the English pack does not accept 8 kHz input.
                        val repeat = if (rate < 16_000) 2 else 1
                        val samples = ShortArray(frames * repeat)
                        for (i in 0 until frames) {
                            var sum = 0
                            for (c in 0 until channels) {
                                sum += if (width == 4) (pcm.float.coerceIn(-1f, 1f) * 32767).toInt()
                                    else pcm.short.toInt()
                            }
                            samples[i * repeat] = (sum / channels).toShort()
                            if (repeat == 2) samples[i * repeat + 1] = samples[i * repeat]
                        }
                        val sampleRate = rate * repeat
                        if (recognizer == null) {
                            recognizerRate = sampleRate
                            recognizer = Recognizer(model, sampleRate.toFloat())
                        }
                        require(sampleRate == recognizerRate)
                        if (samples.isNotEmpty() && recognizer.acceptWaveForm(samples, samples.size)) {
                            append(recognizer.result)
                        }
                    }
                } finally {
                    decoder.releaseOutputBuffer(index, false)
                }
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
            recognizer?.let { append(it.finalResult) }
            return text.toString()
        } finally {
            recognizer?.close()
        }
    }

    private companion object {
        const val MAX_AUDIO_US = 15L * 60 * 1_000_000
    }
}
