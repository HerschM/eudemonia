package org.hashilabs.eudaemonia

import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.RemoteInput
import androidx.core.content.ContextCompat

/**
 * Builds the persistent capture notification. It is public on the lock screen so a thought
 * can be recorded without unlocking. Its body holds symbols only, so they work with one tap
 * without expanding the notification: the microphone (or, while recording, stop) goes to the
 * capture service; the pen opens [WriteNoteActivity] directly. Tapping elsewhere opens the app.
 *
 * While idle it also carries one action that opens Android's inline field (Round 7, decision 3);
 * a reply goes to [WrittenNoteReplyReceiver]. Actions show only when expanded, so the expanded
 * body then shows the microphone alone and the pen is the action underneath.
 */
class CaptureNotificationFactory(private val context: Context) {

    companion object {
        const val CHANNEL_NAME = "Capture"
        const val CHANNEL_DESCRIPTION =
            "Record button for capturing a thought from the lock screen or notification shade."

        private const val REQUEST_OPEN_APP = 0
        private const val REQUEST_START_CAPTURE = 1
        private const val REQUEST_STOP_CAPTURE = 2
        private const val REQUEST_WRITE_NOTE = 3
        private const val REQUEST_WRITE_REPLY = 4
    }

    fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            // Default importance keeps the Record button on the lock screen when the user (or the
            // phone's default) hides silent notifications there. It never makes a sound or buzzes.
            val channel = NotificationChannel(
                EudemoniaForegroundService.CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = CHANNEL_DESCRIPTION
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
            manager.deleteNotificationChannel(EudemoniaForegroundService.LEGACY_CHANNEL_ID)
        }
    }

    /**
     * Idle: the microphone, and the pen beside it when [showsWriteButton]. Recording: the running
     * timer and the stop button.
     */
    private fun bodyView(
        content: CaptureNotificationContent,
        action: PendingIntent,
        writeNote: PendingIntent,
        showsWriteButton: Boolean,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.capture_notification)
        val startedAtMs = content.whenMs
        if (content.isRecording) {
            val elapsed = if (content.usesChronometer && startedAtMs != null) {
                (System.currentTimeMillis() - startedAtMs).coerceAtLeast(0)
            } else {
                0L
            }
            views.setChronometer(
                R.id.capture_notification_chronometer,
                SystemClock.elapsedRealtime() - elapsed,
                content.chronometerFormat,
                content.usesChronometer && startedAtMs != null
            )
            views.setViewVisibility(R.id.capture_notification_chronometer, View.VISIBLE)
            views.setViewVisibility(R.id.capture_notification_stop, View.VISIBLE)
            views.setViewVisibility(R.id.capture_notification_record, View.GONE)
            views.setViewVisibility(R.id.capture_notification_write, View.GONE)
            views.setContentDescription(R.id.capture_notification_stop, content.primaryDescription)
            views.setOnClickPendingIntent(R.id.capture_notification_stop, action)
        } else {
            views.setViewVisibility(R.id.capture_notification_chronometer, View.GONE)
            views.setViewVisibility(R.id.capture_notification_stop, View.GONE)
            views.setViewVisibility(R.id.capture_notification_record, View.VISIBLE)
            views.setContentDescription(R.id.capture_notification_record, content.primaryDescription)
            views.setOnClickPendingIntent(R.id.capture_notification_record, action)
            if (showsWriteButton) {
                views.setViewVisibility(R.id.capture_notification_write, View.VISIBLE)
                views.setContentDescription(R.id.capture_notification_write, content.writeDescription)
                views.setOnClickPendingIntent(R.id.capture_notification_write, writeNote)
            } else {
                views.setViewVisibility(R.id.capture_notification_write, View.GONE)
            }
        }
        return views
    }

    /**
     * The action that opens the inline write field. Its title is a symbol from a resource that may
     * be changed freely; the field's hint is the compose window's.
     */
    private fun writeAction(): NotificationCompat.Action {
        val field = RemoteInput.Builder(WrittenNoteReplyReceiver.KEY_TEXT)
            .setLabel(context.getString(R.string.write_note_hint))
            .build()
        return NotificationCompat.Action.Builder(
            R.drawable.ic_capture_pen,
            context.getString(R.string.capture_notification_write_action),
            WrittenNoteReplyReceiver.pendingIntent(context, REQUEST_WRITE_REPLY)
        )
            .addRemoteInput(field)
            .setAllowGeneratedReplies(false)
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
            .setShowsUserInterface(false)
            .build()
    }

    fun build(state: CaptureState): Notification {
        val content = CaptureNotificationContent.from(state)

        val openApp = PendingIntent.getActivity(
            context,
            REQUEST_OPEN_APP,
            Intent(context, MainActivity::class.java).apply { flags = Intent.FLAG_ACTIVITY_SINGLE_TOP },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val actionIntent = captureServicePendingIntent(
            context,
            content.action,
            if (state.isRecording) REQUEST_STOP_CAPTURE else REQUEST_START_CAPTURE
        )
        // An activity PendingIntent: no service or receiver ever starts an activity (AGENTS.md 4.B).
        val writeNote = WriteNoteActivity.pendingIntent(context, REQUEST_WRITE_NOTE)

        val builder = NotificationCompat.Builder(context, EudemoniaForegroundService.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_capture)
            .setColor(ContextCompat.getColor(context, R.color.capture_accent))
            .setContentTitle(content.title)
            .setContentIntent(openApp)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(bodyView(content, actionIntent, writeNote, content.collapsedShowsWriteButton))
            .setCustomBigContentView(bodyView(content, actionIntent, writeNote, content.expandedShowsWriteButton))

        if (content.carriesWriteAction) builder.addAction(writeAction())

        content.text?.let { builder.setContentText(it) }
        val whenMs = content.whenMs
        // The running timer is in the body ("Recording 0:06 / 5:00"); the header stays free of a second one.
        if (whenMs != null) builder.setWhen(whenMs)
        builder.setUsesChronometer(false).setShowWhen(false)
        return builder.build()
    }
}

/**
 * A PendingIntent that starts [EudemoniaForegroundService] with [action]. Started as a
 * foreground service because the tap may come while the app process is not running.
 */
internal fun captureServicePendingIntent(context: Context, action: String, requestCode: Int): PendingIntent {
    val intent = Intent(context, EudemoniaForegroundService::class.java).apply { this.action = action }
    val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        PendingIntent.getForegroundService(context, requestCode, intent, flags)
    } else {
        PendingIntent.getService(context, requestCode, intent, flags)
    }
}
