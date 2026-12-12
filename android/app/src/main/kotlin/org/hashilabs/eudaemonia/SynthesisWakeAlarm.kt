package org.hashilabs.eudaemonia

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.util.Log

/**
 * The one alarm that wakes the app for the next check of automatic synthesis (Round 8, decision 1).
 *
 * A Dart timer does not advance while the phone sleeps, and nothing else wakes the phone for it, so
 * with the screen off neither the quiet period nor the settle delay would ever end. Dart asks for a
 * wake-up whenever it arms its timer ([schedule]) and cancels it when nothing waits ([cancel]).
 *
 * Inexact on purpose: [AlarmManager.setAndAllowWhileIdle] needs no permission (no exact-alarm
 * permission is declared), may fire a little late and, in Doze, at most about once in nine minutes.
 * The pending intent is an explicit broadcast to [SynthesisWakeReceiver] with a fixed request code,
 * so scheduling again replaces the earlier alarm: at most one is ever pending.
 */
object SynthesisWakeAlarm {
    const val CHANNEL = "org.hashilabs.eudaemonia/synthesis_wake"
    const val METHOD_SCHEDULE = "schedule"
    const val METHOD_CANCEL = "cancel"
    const val METHOD_ON_WAKE = "onWake"
    const val ARGUMENT_DELAY_MS = "delayMs"

    const val MIN_DELAY_MS = 5_000L
    const val MAX_DELAY_MS = 2L * 60L * 60L * 1000L

    private const val TAG = "SynthesisWakeAlarm"
    private const val REQUEST_CODE = 4301

    /** A delay the alarm can keep: at least 5 seconds (no tight loop), at most 2 hours (Dart asks again). */
    fun clampDelayMs(delayMs: Long): Long = delayMs.coerceIn(MIN_DELAY_MS, MAX_DELAY_MS)

    /** Replaces any pending wake-up with one after [delayMs] (clamped). Never throws. */
    fun schedule(context: Context, delayMs: Long) {
        try {
            val manager = context.getSystemService(AlarmManager::class.java) ?: return
            manager.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + clampDelayMs(delayMs),
                pendingIntent(context)
            )
        } catch (e: Exception) {
            Log.w(TAG, "Unable to schedule the synthesis wake-up: ${e.message}")
        }
    }

    /** Removes the pending wake-up, if any. Never throws. */
    fun cancel(context: Context) {
        try {
            context.getSystemService(AlarmManager::class.java)?.cancel(pendingIntent(context))
        } catch (e: Exception) {
            Log.w(TAG, "Unable to cancel the synthesis wake-up: ${e.message}")
        }
    }

    private fun pendingIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            Intent(context, SynthesisWakeReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
}
