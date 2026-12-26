package com.zeroonesupplies.chat

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Short sounds of a discussion, kept decoded so they start at once.
 *
 * They use the notification volume and take no audio focus: music, a voice
 * note or a recording goes on undisturbed.
 */
class ChatSoundPlayer(private val context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val sounds = mutableMapOf<String, Int>()
    private var pool: SoundPool? = null

    fun install(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.zeroonesupplies.chat/sounds").setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> {
                    prepare(call.arguments as? Map<*, *> ?: emptyMap<String, String>())
                    result.success(null)
                }
                "play" -> {
                    play(call.arguments as? String)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun prepare(assets: Map<*, *>) {
        if (pool != null) return
        val created = SoundPool.Builder()
            .setMaxStreams(3)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
        pool = created
        val loader = FlutterInjector.instance().flutterLoader()
        for ((name, asset) in assets) {
            try {
                context.assets.openFd(loader.getLookupKeyForAsset(asset as String)).use {
                    sounds[name as String] = created.load(it, 1)
                }
            } catch (error: java.io.IOException) {
                android.util.Log.w("ChatSounds", "Sound $name unavailable", error)
            }
        }
    }

    private fun play(name: String?) {
        // Some manufacturers let notification sounds through on vibrate.
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        val sound = sounds[name] ?: return
        pool?.play(sound, 1f, 1f, 1, 0, 1f)
    }
}
