package org.hashilabs.eudaemonia

import android.app.backup.BackupAgent
import android.app.backup.BackupDataInput
import android.app.backup.BackupDataOutput
import android.app.backup.FullBackupDataOutput
import android.content.Context
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log

/**
 * Android's full backup, gated by the user's Google backup switch ([BackupPolicy]). When allowed,
 * the platform's own full backup runs and the backup rules choose the files.
 *
 * The system runs this agent in a restricted process: no Flutter engine, no app [android.app.Application]
 * subclass. It reads one preference and calls `super`; after a restore it removes one preference. It touches nothing else.
 */
class EudaemoniaBackupAgent : BackupAgent() {

    override fun onFullBackup(data: FullBackupDataOutput) {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) data.transportFlags else 0
        if (BackupPolicy.shouldBackUp(isEnabledByUser(), flags, Build.VERSION.SDK_INT)) {
            super.onFullBackup(data)
        } else {
            Log.i(TAG, "Google backup is off in Settings; nothing is backed up")
        }
    }

    override fun onQuotaExceeded(backupDataBytes: Long, quotaBytes: Long) {
        Log.w(TAG, "Backup of $backupDataBytes bytes exceeds the quota of $quotaBytes bytes")
    }

    // Key-value backup is not used (android:fullBackupOnly="true").
    override fun onBackup(oldState: ParcelFileDescriptor?, data: BackupDataOutput?, newState: ParcelFileDescriptor?) = Unit

    override fun onRestore(data: BackupDataInput?, appVersionCode: Int, newState: ParcelFileDescriptor?) = Unit

    /**
     * Model files are never backed up or transferred, so the restored "model setup was shown" mark
     * is taken away again: the first start on this phone offers the model setup like a fresh install.
     */
    override fun onRestoreFinished() {
        super.onRestoreFinished()
        try {
            getSharedPreferences(BackupPolicy.PREFERENCES_FILE, Context.MODE_PRIVATE)
                .edit()
                .remove(BackupPolicy.MODEL_SETUP_SHOWN_KEY)
                .commit()
        } catch (e: Exception) {
            Log.w(TAG, "Could not reset the model setup mark after a restore: ${e.message}")
        }
    }

    private fun isEnabledByUser(): Boolean = try {
        getSharedPreferences(BackupPolicy.PREFERENCES_FILE, Context.MODE_PRIVATE)
            .getBoolean(BackupPolicy.PREFERENCE_KEY, false)
    } catch (e: Exception) {
        // A value of another type, or unreadable preferences: treat as off.
        Log.w(TAG, "Could not read the Google backup switch; treating it as off: ${e.message}")
        false
    }

    private companion object {
        const val TAG = "EudaemoniaBackupAgent"
    }
}
