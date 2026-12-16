package com.zeroonesupplies.chat

import java.io.File
import java.net.URL
import java.security.MessageDigest
import java.util.zip.ZipInputStream
import javax.net.ssl.HttpsURLConnection

/** Immutable language packs from the official Vosk catalog. Never transmit chat metadata. */
internal class VoiceModel(val name: String, private val bytes: Long, private val sha256: String) {
    companion object {
        private val models = mapOf(
            "fr-FR" to VoiceModel("vosk-model-small-fr-0.22", 42233323,
                "cabf6180e177eb9b3a9a9d43a437bd5e549f3a7d09525e5d69a3fed787be12ad"),
            "en-US" to VoiceModel("vosk-model-small-en-us-0.15", 41205931,
                "30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498"),
        )
        fun forLanguage(language: String?) = models[language]
        private const val MAX_EXPANDED = 80L * 1024 * 1024
        private const val MAX_SINGLE_FILE = 32L * 1024 * 1024
        private const val MAX_ENTRIES = 32
    }

    fun ready(root: File): Boolean {
        val folder = File(root, name)
        return File(folder, ".verified-$sha256").isFile &&
            File(folder, "am/final.mdl").isFile && File(folder, "conf/model.conf").isFile
    }

    /** Only called after explicit consent. A failed download never becomes an installed model. */
    fun install(root: File, checkActive: () -> Unit) {
        if (ready(root)) return
        require(root.isDirectory || root.mkdirs())
        val staging = File(root, "$name.partial")
        val archive = File(root, "$name.zip")
        try {
            if (staging.exists()) require(staging.deleteRecursively())
            if (archive.exists()) require(archive.delete())
            require(root.usableSpace >= bytes + MAX_EXPANDED + 8 * 1024 * 1024)
            checkActive()
            val request = URL("https://alphacephei.com/vosk/models/$name.zip")
                .openConnection() as HttpsURLConnection
            try {
                request.instanceFollowRedirects = false
                request.connectTimeout = 15000
                request.readTimeout = 20000
                request.useCaches = false
                request.setRequestProperty("Accept-Encoding", "identity")
                require(request.responseCode == 200)
                require(request.contentLengthLong == -1L || request.contentLengthLong == bytes)
                request.inputStream.buffered().use { input ->
                    archive.outputStream().buffered().use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var total = 0L
                        while (true) {
                            checkActive()
                            val read = input.read(buffer)
                            if (read == -1) break
                            total += read
                            require(total <= bytes)
                            output.write(buffer, 0, read)
                        }
                    }
                }
            } finally {
                request.disconnect()
            }
            checkActive()
            verify(archive)
            require(staging.mkdir())
            unpack(archive, staging, checkActive)
            require(File(staging, ".verified-$sha256").createNewFile())
            checkActive()
            val installed = File(root, name)
            if (installed.exists()) require(installed.deleteRecursively())
            require(staging.renameTo(installed))
        } finally {
            archive.delete()
            staging.deleteRecursively()
        }
    }

    internal fun verify(archive: File) {
        require(archive.length() == bytes)
        val hash = MessageDigest.getInstance("SHA-256")
        archive.inputStream().buffered().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read == -1) break
                hash.update(buffer, 0, read)
            }
        }
        require(hash.digest().joinToString("") { "%02x".format(it) } == sha256)
    }

    internal fun unpack(archive: File, destination: File, checkActive: () -> Unit) {
        val safeRoot = destination.canonicalPath + File.separator
        val safeName = Regex("[A-Za-z0-9_-][A-Za-z0-9_.-]*")
        val buffer = ByteArray(64 * 1024)
        var entries = 0
        var total = 0L
        ZipInputStream(archive.inputStream().buffered()).use { input ->
            while (true) {
                checkActive()
                val entry = input.nextEntry ?: break
                require(++entries <= MAX_ENTRIES)
                require(entry.name.startsWith("$name/"))
                val relative = entry.name.removePrefix("$name/").removeSuffix("/")
                if (relative.isEmpty() && entry.isDirectory) continue
                require(relative.split('/').all { safeName.matches(it) })
                val target = File(destination, relative)
                require(target.canonicalPath.startsWith(safeRoot))
                if (entry.isDirectory) {
                    require(target.isDirectory || target.mkdirs())
                    continue
                }
                val parent = requireNotNull(target.parentFile)
                require(parent.isDirectory || parent.mkdirs())
                require(target.createNewFile())
                var size = 0L
                target.outputStream().buffered().use { output ->
                    while (true) {
                        checkActive()
                        val read = input.read(buffer)
                        if (read == -1) break
                        size += read
                        total += read
                        require(size <= MAX_SINGLE_FILE && total <= MAX_EXPANDED)
                        output.write(buffer, 0, read)
                    }
                }
            }
        }
    }
}
