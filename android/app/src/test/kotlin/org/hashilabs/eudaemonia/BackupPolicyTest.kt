package org.hashilabs.eudaemonia

import android.app.backup.BackupAgent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BackupPolicyTest {

    private val d2d = BackupPolicy.FLAG_DEVICE_TO_DEVICE_TRANSFER
    private val encrypted = BackupPolicy.FLAG_CLIENT_SIDE_ENCRYPTION_ENABLED

    @Test
    fun flagsMatchTheAndroidConstants() {
        assertEquals(BackupAgent.FLAG_DEVICE_TO_DEVICE_TRANSFER, d2d)
        assertEquals(BackupAgent.FLAG_CLIENT_SIDE_ENCRYPTION_ENABLED, encrypted)
    }

    @Test
    fun theSwitchIsReadFromFlutterSharedPreferencesUnderTheDocumentedKey() {
        assertEquals("FlutterSharedPreferences", BackupPolicy.PREFERENCES_FILE)
        assertEquals("flutter.backup.androidBackupEnabled", BackupPolicy.PREFERENCE_KEY)
    }

    @Test
    fun aDeviceToDeviceTransferIsAlwaysAllowedFromAndroid9() {
        for (sdk in listOf(28, 30, 31, 35)) {
            for (enabled in listOf(false, true)) {
                assertTrue("sdk $sdk enabled $enabled", BackupPolicy.shouldBackUp(enabled, d2d, sdk))
                assertTrue("sdk $sdk enabled $enabled", BackupPolicy.shouldBackUp(enabled, d2d or encrypted, sdk))
            }
        }
    }

    @Test
    fun aCloudBackupRunsOnlyWhenTheSwitchIsOn() {
        for (sdk in listOf(28, 30, 31, 35)) {
            for (flags in listOf(0, encrypted)) {
                assertFalse("sdk $sdk flags $flags", BackupPolicy.shouldBackUp(false, flags, sdk))
                assertTrue("sdk $sdk flags $flags", BackupPolicy.shouldBackUp(true, flags, sdk))
            }
        }
    }

    @Test
    fun belowAndroid9TheTransportIsUnknownSoOnlyTheSwitchDecides() {
        for (sdk in listOf(24, 26, 27)) {
            for (flags in listOf(0, d2d, encrypted, d2d or encrypted)) {
                assertFalse("sdk $sdk flags $flags", BackupPolicy.shouldBackUp(false, flags, sdk))
                assertTrue("sdk $sdk flags $flags", BackupPolicy.shouldBackUp(true, flags, sdk))
            }
        }
    }
}
