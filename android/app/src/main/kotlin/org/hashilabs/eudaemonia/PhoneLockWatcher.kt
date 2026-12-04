package org.hashilabs.eudaemonia

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.util.Log
import androidx.core.content.ContextCompat

/** The moments at which the phone's lock state may have changed. */
enum class PhoneLockEvent { SCREEN_OFF, SCREEN_ON, USER_PRESENT }

/** Whether the phone counts as locked after a [PhoneLockEvent]; pure so it can be unit-tested. */
object PhoneLockRule {

    fun eventFor(action: String?): PhoneLockEvent? = when (action) {
        Intent.ACTION_SCREEN_OFF -> PhoneLockEvent.SCREEN_OFF
        Intent.ACTION_SCREEN_ON -> PhoneLockEvent.SCREEN_ON
        Intent.ACTION_USER_PRESENT -> PhoneLockEvent.USER_PRESENT
        else -> null
    }

    /**
     * [keyguardLocked] is what Android reports at that moment. When the screen goes off the lock
     * screen is often not up yet, so the phone counts as locked at once: what is shown next is the
     * lock screen. When the screen comes back on, Android's answer decides (a phone with no lock
     * screen, or one woken before its lock delay ran out, is unlocked). Unlocking always unlocks.
     */
    fun lockedAfter(event: PhoneLockEvent, keyguardLocked: Boolean): Boolean = when (event) {
        PhoneLockEvent.SCREEN_OFF -> true
        PhoneLockEvent.SCREEN_ON -> keyguardLocked
        PhoneLockEvent.USER_PRESENT -> false
    }
}

/** Reads whether a lock screen is in front right now. */
object PhoneLock {
    private const val TAG = "PhoneLock"

    /** [whenUnknown] is the answer when Android cannot be asked. */
    fun isLocked(context: Context, whenUnknown: Boolean): Boolean = try {
        context.getSystemService(KeyguardManager::class.java)?.isKeyguardLocked ?: whenUnknown
    } catch (e: Exception) {
        Log.w(TAG, "Unable to read the lock state: ${e.message}")
        whenUnknown
    }
}

/**
 * Follows the phone's lock state for the capture notification, which shows a different form on
 * the lock screen (see [CaptureNotificationContent]). [onChanged] is called on the main thread
 * each time [locked] flips. Owned by [EudaemoniaForegroundService]: [start] and [stop] with it.
 */
class PhoneLockWatcher(private val context: Context, private val onChanged: () -> Unit) {

    companion object {
        private const val TAG = "PhoneLockWatcher"
    }

    @Volatile
    var locked: Boolean = PhoneLock.isLocked(context, whenUnknown = false)
        private set

    private var registered = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent?) {
            val event = PhoneLockRule.eventFor(intent?.action) ?: return
            val now = PhoneLockRule.lockedAfter(event, PhoneLock.isLocked(context, whenUnknown = locked))
            if (now == locked) return
            locked = now
            onChanged()
        }
    }

    fun start() {
        if (registered) return
        try {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            }
            // Exported on purpose: the unlock broadcast comes from the system's lock-screen app, which
            // is not the system user, and a not-exported receiver never gets it (seen on Android 16).
            // All three are protected broadcasts, so no ordinary app can send them.
            ContextCompat.registerReceiver(context, receiver, filter, ContextCompat.RECEIVER_EXPORTED)
            registered = true
        } catch (e: Exception) {
            Log.w(TAG, "Unable to follow the lock state: ${e.message}")
        }
    }

    fun stop() {
        if (!registered) return
        registered = false
        try {
            context.unregisterReceiver(receiver)
        } catch (e: Exception) {
            Log.w(TAG, "Unable to stop following the lock state: ${e.message}")
        }
    }
}
