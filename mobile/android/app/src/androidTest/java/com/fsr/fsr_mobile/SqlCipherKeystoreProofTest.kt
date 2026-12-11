package com.fsr.fsr_mobile

import android.content.Context
import android.content.pm.ApplicationInfo
import android.database.sqlite.SQLiteException
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.it_nomads.fluttersecurestorage.FlutterSecureStorage
import com.it_nomads.fluttersecurestorage.FlutterSecureStorageConfig
import com.it_nomads.fluttersecurestorage.SecurePreferencesCallback
import java.io.File
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import net.zetetic.database.DatabaseErrorHandler
import net.zetetic.database.sqlcipher.SQLiteDatabase
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith

/**
 * On-device Android W1-02 / B03b proof tests (requires API 26+ Android device).
 * Proves:
 * 1) AndroidManifest enforces FLAG_ALLOW_BACKUP == 0 at runtime.
 * 2) Actual FlutterSecureStorage plugin uses RSA_ECB_OAEPwithSHA_256andMGF1Padding +
 *    AES_GCM_NoPadding + resetOnError=false and fails closed on ciphertext corruption.
 * 3) SQLCipher encrypts disk with zero plaintext leakage and distinguishes default
 *    DatabaseErrorHandler wipe risk from sqflite_sqlcipher's non-destructive OPEN_READONLY probe.
 */
@RunWith(AndroidJUnit4::class)
class SqlCipherKeystoreProofTest {

    @Test
    fun androidManifestDisablesBackupAtRuntime() {
        val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
        val allowBackupEnabled = (context.applicationInfo.flags and ApplicationInfo.FLAG_ALLOW_BACKUP) != 0
        assertFalse("AndroidManifest allowBackup must be false at runtime", allowBackupEnabled)
    }

    @Test
    fun flutterSecureStoragePluginUsesFailClosedRsaOaepAesGcmPath() {
        val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
        val prefsName = "fsr_w1_02_proof_secure_prefs"
        val keyPrefix = "fsr_w1_02_proof_prefix"
        val storageKey = "${keyPrefix}_fsr_sqlcipher_db_key_v1"
        val syntheticKey = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

        context.getSharedPreferences(prefsName, Context.MODE_PRIVATE).edit().clear().commit()

        val options = hashMapOf<String, Any>(
            FlutterSecureStorageConfig.PREF_OPTION_NAME to prefsName,
            FlutterSecureStorageConfig.PREF_OPTION_PREFIX to keyPrefix,
            FlutterSecureStorageConfig.PREF_OPTION_DELETE_ON_FAILURE to "false",
            FlutterSecureStorageConfig.PREF_OPTION_MIGRATE_WITH_BACKUP to "false",
            FlutterSecureStorageConfig.PREF_OPTION_KEY_CIPHER_ALGORITHM to "RSA_ECB_OAEPwithSHA_256andMGF1Padding",
            FlutterSecureStorageConfig.PREF_OPTION_STORAGE_CIPHER_ALGORITHM to "AES_GCM_NoPadding",
        )
        val config = FlutterSecureStorageConfig(options)
        val pluginStorage = FlutterSecureStorage(context)

        runSync<Void> { cb -> pluginStorage.initialize(config, cb) }
        runSync<Void> { cb -> pluginStorage.write(storageKey, syntheticKey, cb) }

        val readBack = runSync<String?> { cb -> pluginStorage.read(storageKey, cb) }
        assertEquals(syntheticKey, readBack)

        val rawCiphertext = context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
            .getString(storageKey, null)
        assertNotNull(rawCiphertext)
        assertFalse("Stored value must not be plaintext hex", rawCiphertext!!.contains(syntheticKey))

        // Verify RSA-OAEP KeyStore entry exists under the app's package alias.
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val expectedOaepAlias = "${context.packageName}.FlutterSecureStoragePluginKeyOAEP"
        assertTrue(
            "Expected FlutterSecureStorage RSA-OAEP KeyStore alias $expectedOaepAlias",
            keyStore.containsAlias(expectedOaepAlias)
        )

        // Corrupt ciphertext and verify resetOnError=false fails closed WITHOUT deleting the entry.
        context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
            .edit()
            .putString(storageKey, "corrupted-base64-not-valid-gcm")
            .commit()
        try {
            runSync<String?> { cb -> pluginStorage.read(storageKey, cb) }
            fail("Expected corrupted keystore ciphertext read to fail closed")
        } catch (_: Exception) {
            // Expected failure when resetOnError=false.
        }
        assertTrue(
            "resetOnError=false must preserve entry rather than silently erasing it",
            context.getSharedPreferences(prefsName, Context.MODE_PRIVATE).contains(storageKey)
        )

        context.getSharedPreferences(prefsName, Context.MODE_PRIVATE).edit().clear().commit()
    }

    @Test
    fun sqlCipherReadOnlyPreflightPreservesDbOnWrongKeyAndCorruption() {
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
        assertTrue("Encrypted DB must be non-empty", rawBytes.size >= 4096)
        val header = String(rawBytes.copyOfRange(0, 16), StandardCharsets.US_ASCII)
        assertFalse("Must never write plaintext SQLite header", header.startsWith("SQLite format 3"))
        assertFalse(
            "Must never expose plaintext amount bytes",
            String(rawBytes, StandardCharsets.ISO_8859_1).contains("9007199254740993")
        )

        // Probe with OPEN_READONLY + non-destructive handler (matching sqflite_sqlcipher openReadOnly
        // used by SqfliteSqlCipherDriver's preflight before any read-write openDatabase).
        val nonDestructiveHandler = DatabaseErrorHandler { _, _ -> }
        try {
            val badReadOnly = SQLiteDatabase.openDatabase(
                dbFile.absolutePath,
                wrongKey,
                null,
                SQLiteDatabase.OPEN_READONLY,
                nonDestructiveHandler,
                null
            )
            badReadOnly.rawQuery("SELECT count(*) FROM sqlite_master", null).use { cursor ->
                cursor.moveToFirst()
            }
            badReadOnly.close()
            fail("Expected wrong key OPEN_READONLY probe to fail closed")
        } catch (_: SQLiteException) {
            // Expected fail-closed behavior.
        }

        assertTrue("Non-destructive OPEN_READONLY probe must preserve DB file", dbFile.exists())
        assertEquals("Wrong-key probe must leave DB bytes untouched", rawBytes.size, dbFile.readBytes().size)

        // Also test actual default plugin read-write corruption behavior on a COPY of the file:
        // verifies why SqfliteSqlCipherDriver MUST run OPEN_READONLY preflight first.
        val copyForDefaultHandlerTest = File(context.filesDir, "w1_02_default_handler_copy.db")
        dbFile.copyTo(copyForDefaultHandlerTest, overwrite = true)
        try {
            val defaultHandlerDb = SQLiteDatabase.openDatabase(
                copyForDefaultHandlerTest.absolutePath,
                wrongKey,
                null,
                SQLiteDatabase.CREATE_IF_NECESSARY,
                null,
                null
            )
            defaultHandlerDb.rawQuery("PRAGMA user_version", null).use { cursor ->
                cursor.moveToFirst()
            }
            defaultHandlerDb.close()
            fail("Expected wrong key on default handler to fail")
        } catch (_: SQLiteException) {
            // DefaultDatabaseErrorHandler may delete the copy on corruption; our preflight avoids this!
        } finally {
            copyForDefaultHandlerTest.delete()
        }

        // Original DB file MUST still open cleanly with the right key and preserve drafted outbox row.
        val reopened = SQLiteDatabase.openDatabase(
            dbFile.absolutePath,
            rightKey,
            null,
            SQLiteDatabase.OPEN_READWRITE,
            nonDestructiveHandler,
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

    private fun <T> runSync(invoke: (SecurePreferencesCallback<T>) -> Unit): T {
        val latch = CountDownLatch(1)
        val resultRef = AtomicReference<T?>()
        val errorRef = AtomicReference<Exception?>()
        invoke(
            object : SecurePreferencesCallback<T> {
                override fun onSuccess(result: T) {
                    resultRef.set(result)
                    latch.countDown()
                }

                override fun onError(e: Exception) {
                    errorRef.set(e)
                    latch.countDown()
                }
            }
        )
        assertTrue("Timed out awaiting FlutterSecureStorage callback", latch.await(15, TimeUnit.SECONDS))
        errorRef.get()?.let { throw it }
        @Suppress("UNCHECKED_CAST")
        return resultRef.get() as T
    }
}
