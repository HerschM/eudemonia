package org.hashilabs.eudaemonia

import android.app.NotificationManager
import org.junit.Assert.assertEquals
import org.junit.Test

class CaptureNotificationBlockTest {

    @Test
    fun appNotificationsOffIsAnAppBlockWhateverTheChannelSays() {
        for (importance in listOf(null, NotificationManager.IMPORTANCE_NONE, NotificationManager.IMPORTANCE_DEFAULT)) {
            assertEquals(CaptureNotificationBlock.APP, CaptureNotificationBlock.from(false, importance))
        }
    }

    @Test
    fun aChannelSetToNoneIsAChannelBlock() {
        assertEquals(
            CaptureNotificationBlock.CHANNEL,
            CaptureNotificationBlock.from(true, NotificationManager.IMPORTANCE_NONE)
        )
    }

    @Test
    fun anyOtherChannelImportanceIsNotBlocked() {
        for (importance in listOf(
            NotificationManager.IMPORTANCE_MIN,
            NotificationManager.IMPORTANCE_LOW,
            NotificationManager.IMPORTANCE_DEFAULT,
            NotificationManager.IMPORTANCE_HIGH,
        )) {
            assertEquals(CaptureNotificationBlock.NONE, CaptureNotificationBlock.from(true, importance))
        }
    }

    @Test
    fun aChannelThatDoesNotExistYetIsNotBlocked() {
        assertEquals(CaptureNotificationBlock.NONE, CaptureNotificationBlock.from(true, null))
    }

    @Test
    fun theWireNamesAreWhatDartReads() {
        assertEquals(
            listOf("none", "app", "channel"),
            CaptureNotificationBlock.values().map { it.wire }
        )
    }
}
