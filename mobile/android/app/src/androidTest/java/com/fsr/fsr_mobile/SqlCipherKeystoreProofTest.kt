package com.fsr.fsr_mobile

import android.content.Context
import android.database.sqlite.SQLiteException
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import net.zetetic.database.DatabaseErrorHandler
import net.zetetic.database.sqlcipher.SQLiteDatabase
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith

/**
 * On-device Android W1-02 / B03b proof test (requires API 26+ Android device/emulator).
 * Proves:
 * 1) SQLCipher encrypts the local database on disk (no plaintext SQLite header).
 * 2) Opening with an incorrect key fails closed without corrupting or wiping the DB file.
 * 3) Opening with the correct key recovers persisted synthetic offline outbox drafts.
 * 4) AndroidKeyStore wraps/unwraps a local AES-256-GCM key material entry on-device.
 */
@RunWith(AndroidJUnit4::class)
class SqlCipherKeystoreProofTest {

    @Test
    fun sqlCipherEncryptsDiskAndFailsClosedOnWrongKey() {
        System.loadLibrary("sqlcipher")
        val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
        val dbFile = File(context.filesDir, "w1_02_proof_synthetic.db")
        if (dbFile.exists()) {
            dbFile.delete()
        }

        val rightKey = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
        val wrongKey = "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210"

        val db = SQLiteDatabase.openOrCreateDatabase(dbFile.absolutePath, rightKey, null, null)
        try {
            db.execSQL(
                "CREATE TABLE IF NOT EXISTS pending_outbox (" +
                    "command_id TEXT PRIMARY KEY, " +
                    "amount_minor_str TEXT NOT NULL)"
            )
            db.execSQL(
                "INSERT INTO pending_outbox (command_id, amount_minor_str) " +
                    "VALUES ('cmd-synth-01', '9007199254740993')"
            )
        } finally {
            db.close()
        }

        val rawBytes = dbFile.readBytes()
        assertTrue("Encrypted DB must be non-empty", rawBytes.size >= 1024)
        val header = String(rawBytes.copyOfRange(0, 16), StandardCharsets.US_ASCII)
        assertFalse("Must never write plaintext SQLite header", header.startsWith("SQLite format 3"))
        assertFalse(
            "Must never expose plaintext amount bytes",
            String(rawBytes, StandardCharsets.ISO_8859_1).contains("9007199254740993")
        )

        val nonDestructiveErrorHandler = DatabaseErrorHandler { _, _ -> }
        try {
            val badDb = SQLiteDatabase.openDatabase(
                dbFile.absolutePath,
                wrongKey,
                null,
                SQLiteDatabase.OPEN_READONLY,
                nonDestructiveErrorHandler,
                null
            )
            badDb.rawQuery("SELECT count(*) FROM sqlite_master", null).use { cursor ->
                cursor.moveToFirst()
            }
            badDb.close()
            fail("Expected wrong key to fail closed")
        } catch (_: SQLiteException) {
            // Expected fail-closed behavior.
        }

        assertTrue("Wrong-key failure must preserve DB file", dbFile.exists())
        val reopened = SQLiteDatabase.openDatabase(
            dbFile.absolutePath,
            rightKey,
            null,
            SQLiteDatabase.OPEN_READWRITE,
            nonDestructiveErrorHandler,
            null
        )
        try {
            reopened.rawQuery(
                "SELECT amount_minor_str FROM pending_outbox WHERE command_id = 'cmd-synth-01'",
                null
            ).use { cursor ->
                assertTrue(cursor.moveToFirst())
                assertEquals("9007199254740993", cursor.getString(0))
            }
        } finally {
            reopened.close()
            dbFile.delete()
        }
    }

    @Test
    fun androidKeyStoreWrapsLocalKeyWithoutCloudExport() {
        val alias = "fsr_w1_02_proof_aes_key"
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (keyStore.containsAlias(alias)) {
            keyStore.deleteEntry(alias)
        }

        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        generator.init(spec)
        val secretKey: SecretKey = generator.generateKey()

        val payload = "synthetic-sqlcipher-db-key-material".toByteArray(StandardCharsets.UTF_8)
        val encryptCipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, secretKey)
        }
        val iv = encryptCipher.iv
        val ciphertext = encryptCipher.doFinal(payload)

        val loadedKey = (keyStore.getKey(alias, null) as SecretKey)
        val decryptCipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, loadedKey, GCMParameterSpec(128, iv))
        }
        val decrypted = decryptCipher.doFinal(ciphertext)
        assertArrayEquals(payload, decrypted)
        keyStore.deleteEntry(alias)
    }
}
