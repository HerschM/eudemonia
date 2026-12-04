package org.hashilabs.eudaemonia

import android.app.NotificationManager

/**
 * Why Android may be hiding the Record notification although the notification permission is granted
 * (user report 2026-12-04: after turning the notification off from its long-press menu the app still
 * said notifications were on). Long-pressing "turn off" blocks the notification channel, not the app;
 * only the user can undo that, in Android's page for that channel. Pure so it can be unit-tested;
 * [wire] is what the method channel sends to Dart.
 */
enum class CaptureNotificationBlock(val wire: String) {
    NONE("none"),
    /** All of the app's notifications are off. */
    APP("app"),
    /** The Record notification's own channel is off. */
    CHANNEL("channel");

    companion object {
        /** [channelImportance] is null before Android 8 and while the channel does not exist yet. */
        fun from(appNotificationsEnabled: Boolean, channelImportance: Int?): CaptureNotificationBlock = when {
            !appNotificationsEnabled -> APP
            channelImportance == NotificationManager.IMPORTANCE_NONE -> CHANNEL
            else -> NONE
        }
    }
}
