package org.hashilabs.eudaemonia

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.util.Log

/**
 * The alarm of [SynthesisWakeAlarm] went off: tells Dart to check whether thoughts are due for
 * synthesis (Round 8, decision 1).
 *
 * With a Flutter engine alive it takes a bounded partial wake lock of its own, so the processor
 * stays awake until Dart has started the run (the run then holds its own lock through
 * [ProcessingWakeLock]), and tells Dart through [SynthesisWakeEvents]. With no engine alive it does
 * nothing: no wake lock, no service, and never an activity (AGENTS.md 4.B, No Rogue Launches); the
 * waiting thoughts are checked when the app is next opened. Reached only through the alarm's
 * explicit pending intent (not exported).
 */
class SynthesisWakeReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "SynthesisWakeReceiver"
        const val WAKE_LOCK_TAG = "Eudae:synthesis-wake"

        /** Never taken without a timeout: a Dart that never starts the run cannot drain the battery. */
        const val WAKE_LOCK_TIMEOUT_MS = 30_000L

        private var wakeLock: PowerManager.WakeLock? = null

        /**
         * The receiver's whole decision, apart from Android: with an engine the processor is held
         * awake first, then Dart is told; a lock that cannot be taken does not keep Dart from being
         * told. True when Dart was told.
         */
        fun handleWake(hasEngine: Boolean, holdAwake: () -> Unit, tellDart: () -> Unit): Boolean {
            if (!hasEngine) return false
            try {
                holdAwake()
            } catch (e: Exception) {
                Log.w(TAG, "Unable to hold the processor awake: ${e.message}")
            }
            tellDart()
            return true
        }

        /** One lock, not reference counted: a second wake-up restarts the same 30 seconds. */
        @Synchronized
        private fun holdProcessorAwake(context: Context) {
            val lock = wakeLock ?: (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG)
                .apply { setReferenceCounted(false) }
                .also { wakeLock = it }
            lock.acquire(WAKE_LOCK_TIMEOUT_MS)
        }
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val appContext = context.applicationContext ?: context
        handleWake(
            hasEngine = SynthesisWakeEvents.hasListener(),
            holdAwake = { holdProcessorAwake(appContext) },
            tellDart = { SynthesisWakeEvents.notifyWake() }
        )
    }
}
