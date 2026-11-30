package org.hashilabs.eudaemonia

/**
 * Decides whether a full backup of the app's data may run. Which files it carries is set by the
 * backup rules (`res/xml/data_extraction_rules.xml`, `res/xml/backup_rules.xml` and its `xml-v28` variant); this only
 * decides whether anything is handed over at all.
 *
 * A device-to-device transfer (Android 9+) is always allowed: the data goes straight to the user's
 * own new phone. Anything else, a cloud backup or a transport that cannot be told apart below
 * Android 9, runs only when the user switched Google backup on in Settings.
 */
object BackupPolicy {
    /** `BackupAgent.FLAG_CLIENT_SIDE_ENCRYPTION_ENABLED` (API 28). */
    const val FLAG_CLIENT_SIDE_ENCRYPTION_ENABLED = 1

    /** `BackupAgent.FLAG_DEVICE_TO_DEVICE_TRANSFER` (API 28). */
    const val FLAG_DEVICE_TO_DEVICE_TRANSFER = 2

    /** The file Flutter's legacy `SharedPreferences` API writes. */
    const val PREFERENCES_FILE = "FlutterSharedPreferences"

    /** `SharedPreferencesAndroidBackupStore.key` in `lib/features/settings/android_backup_settings.dart`, with Flutter's prefix. */
    const val PREFERENCE_KEY = "flutter.backup.androidBackupEnabled"

    /** `ModelSettings`' "setup was shown" key in `lib/features/models/application/model_settings.dart`, with Flutter's prefix. */
    const val MODEL_SETUP_SHOWN_KEY = "flutter.models.setupShown"

    private const val FIRST_SDK_WITH_TRANSPORT_FLAGS = 28

    fun shouldBackUp(enabled: Boolean, transportFlags: Int, sdkInt: Int): Boolean {
        if (enabled) return true
        return sdkInt >= FIRST_SDK_WITH_TRANSPORT_FLAGS &&
            transportFlags and FLAG_DEVICE_TO_DEVICE_TRANSFER != 0
    }
}
