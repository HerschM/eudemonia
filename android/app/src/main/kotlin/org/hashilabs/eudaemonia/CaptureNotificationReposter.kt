package org.hashilabs.eudaemonia

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Puts the capture notification back after the user swiped it away.
 *
 * Since Android 14 an ongoing notification can be swiped away while the phone is unlocked, also
 * the one of a running foreground service. The Record button is the app's way to capture from
 * outside, so the notification returns at once (user report 2026-12-04: "I was able to swipe away
 * the notification … that should not have happened"). Whoever does not want it switches off
 * `Keep capture ready in the background` in Settings, which removes it for good.
 *
 * Reached only through the notification's delete intent (not exported), and through [repost] when
 * the app's screen comes to the front. It only posts a notification: it starts no service and no
 * activity (AGENTS.md 4.B).
 */
class CaptureNotificationReposter : BroadcastReceiver() {

    companion object {
        private const val TAG = "CaptureNotifReposter"

        /** The notification's delete intent: an explicit broadcast to this receiver. */
        fun pendingIntent(context: Context, requestCode: Int): PendingIntent =
            PendingIntent.getBroadcast(
                context,
                requestCode,
                Intent(context, CaptureNotificationReposter::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )

        /** Posts the capture notification for the current capture and lock state. */
        fun repost(context: Context) {
            try {
                val state = CaptureCore.get(context).state
                context.getSystemService(NotificationManager::class.java)
                    ?.notify(EudaemoniaForegroundService.NOTIFICATION_ID, CaptureNotificationFactory(context).build(state))
            } catch (e: Exception) {
                Log.w(TAG, "Unable to put the capture notification back: ${e.message}")
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent?) {
        repost(context.applicationContext ?: context)
    }
}
