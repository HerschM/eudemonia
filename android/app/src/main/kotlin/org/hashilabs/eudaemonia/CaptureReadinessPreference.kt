package org.hashilabs.eudaemonia

import android.content.Context
import android.util.Log

/**
 * The user's choice behind Settings > `Keep capture ready in the background` (user report
 * 2026-12-04: the switch only stopped the service for now and nothing was stored, so the next launch,
 * widget tap or phone restart brought the notification back). On by default. While it is off the
 * capture service exists only for a recording and no Record notification is posted. Stored in private
 * preferences, one boolean under [KEY].
 */
object CaptureReadinessPreference {
    private const val TAG = "CaptureReadiness"
    private const val PREFERENCES = "capture_service"
    private const val KEY = "keep_ready"

    /** A failure to read counts as on: the default is the notification being there. */
    fun isOn(context: Context): Boolean = try {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getBoolean(KEY, true)
    } catch (e: Exception) {
        Log.w(TAG, "Unable to read whether capture is kept ready: ${e.message}")
        true
    }

    fun set(context: Context, on: Boolean) {
        try {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putBoolean(KEY, on).apply()
        } catch (e: Exception) {
            Log.w(TAG, "Unable to remember that capture is kept ready=$on: ${e.message}")
        }
    }
}
