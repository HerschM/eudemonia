package org.hashilabs.eudaemonia

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import android.widget.Toast
import androidx.core.app.RemoteInput

/**
 * Receives a thought typed into the capture notification's inline field (Round 7, decision 3) and
 * saves it through [WrittenNoteSaver], as the compose window does. Works with no Flutter engine,
 * never starts an activity or a service, and blocks only for the few bytes the note takes on disk.
 *
 * In every case it re-posts the capture notification for the current capture state: that ends the
 * system's "sending" spinner and clears the typed text from under the notification.
 */
class WrittenNoteReplyReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "WrittenNoteReply"

        /** Key of the typed text in the inline field's results. */
        const val KEY_TEXT = "written_note_text"

        /**
         * An explicit broadcast to this receiver. Mutable because the system adds the typed text
         * to the intent (required for RemoteInput on Android 12+).
         */
        fun pendingIntent(context: Context, requestCode: Int): PendingIntent {
            val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            return PendingIntent.getBroadcast(
                context,
                requestCode,
                Intent(context, WrittenNoteReplyReceiver::class.java),
                mutable or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val appContext = context.applicationContext ?: context
        try {
            val reply = intent?.let { RemoteInput.getResultsFromIntent(it) }?.getCharSequence(KEY_TEXT)
            val text = WriteNoteRules.noteFromReply(reply)
            if (text != null && !WrittenNoteSaver.forContext(appContext).save(text)) {
                Toast.makeText(appContext, R.string.write_note_save_failed, Toast.LENGTH_LONG).show()
            }
        } catch (e: Exception) {
            Log.e(TAG, "Unable to handle the written reply: ${e.message}")
        } finally {
            repostCaptureNotification(appContext)
        }
    }

    private fun repostCaptureNotification(context: Context) {
        try {
            val state = CaptureCore.get(context).state
            context.getSystemService(NotificationManager::class.java)
                ?.notify(EudaemoniaForegroundService.NOTIFICATION_ID, CaptureNotificationFactory(context).build(state))
        } catch (e: Exception) {
            Log.w(TAG, "Unable to re-post the capture notification: ${e.message}")
        }
    }
}
