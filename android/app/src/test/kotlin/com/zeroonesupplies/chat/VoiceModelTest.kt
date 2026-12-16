package com.zeroonesupplies.chat

import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.security.MessageDigest
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class VoiceModelTest {
    @get:Rule val temp = TemporaryFolder()

    private fun sample(vararg names: String): File {
        val file = temp.newFile()
        ZipOutputStream(file.outputStream()).use { out ->
            names.forEach { name ->
                out.putNextEntry(ZipEntry(name))
                out.write(ByteArray(24))
                out.closeEntry()
            }
        }
        return file
    }

    @Test fun rejectsChangedDownloadBeforeUnpacking() {
        val zip = sample("model/am/final.mdl")
        assertThrows(IllegalArgumentException::class.java) {
            VoiceModel("model", zip.length(), "00").verify(zip)
        }
    }

    @Test fun rejectsTraversalAndWrongRoot() {
        val model = VoiceModel("model", 100, "00")
        for (name in listOf("model/../secret", "other/am/model", "model/ab\\cd", "/model/c")) {
            assertThrows(IllegalArgumentException::class.java) {
                model.unpack(sample(name), temp.newFolder()) {}
            }
        }
        assertFalse(File(temp.root, "secret").exists())
    }

    @Test fun verifiesAndUnpacksRegularFiles() {
        val zip = sample("model/am/final.mdl", "model/conf/model.conf")
        val hash = MessageDigest.getInstance("SHA-256").digest(zip.readBytes())
            .joinToString("") { "%02x".format(it) }
        val model = VoiceModel("model", zip.length(), hash)
        model.verify(zip)
        val dir = temp.newFolder()
        model.unpack(zip, dir) {}
        assertEquals(24, File(dir, "am/final.mdl").length())
    }

    @Test fun refusesTooManyEntries() {
        val zip = sample(*(0..45).map { "model/$it" }.toTypedArray())
        assertThrows(IllegalArgumentException::class.java) {
            VoiceModel("model", zip.length(), "00").unpack(zip, temp.newFolder()) {}
        }
    }
}
