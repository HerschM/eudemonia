package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The line the idle capture notification carries while thoughts wait for the app (Round 8, answer
 * r8-03: the app writes notes only while its Flutter engine is alive, and the notification says so
 * where it matters). Pure rules; the numbers they take are read in [WaitingForApp.currentLine].
 */
class WaitingForAppTest {

    @Test
    fun noThoughtsNoText() {
        assertNull(WaitingForApp.text(0))
    }

    @Test
    fun aCountBelowZeroIsNoThoughts() {
        assertNull(WaitingForApp.text(-3))
    }

    @Test
    fun oneThoughtWaits() {
        assertEquals("1 thought waits: open the app", WaitingForApp.text(1))
    }

    @Test
    fun severalThoughtsWait() {
        assertEquals("2 thoughts wait: open the app", WaitingForApp.text(2))
        assertEquals("12 thoughts wait: open the app", WaitingForApp.text(12))
    }

    @Test
    fun anEngineAttachedMeansNoLine() {
        assertNull(WaitingForApp.line(engineAttached = true, isRecording = false, reportedCount = 3, inboxCount = 2))
    }

    @Test
    fun aRecordingMeansNoLine() {
        assertNull(WaitingForApp.line(engineAttached = false, isRecording = true, reportedCount = 3, inboxCount = 2))
    }

    @Test
    fun nothingWaitingMeansNoLine() {
        assertNull(WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = 0, inboxCount = 0))
    }

    @Test
    fun whatTheAppReportedAloneIsCounted() {
        assertEquals(
            "3 thoughts wait: open the app",
            WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = 3, inboxCount = 0),
        )
    }

    @Test
    fun whatSitsInTheInboxesAloneIsCounted() {
        assertEquals(
            "1 thought waits: open the app",
            WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = 0, inboxCount = 1),
        )
    }

    @Test
    fun bothAreAdded() {
        assertEquals(
            "5 thoughts wait: open the app",
            WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = 3, inboxCount = 2),
        )
    }

    @Test
    fun aNegativeNumberIsNeverSubtracted() {
        assertEquals(
            "2 thoughts wait: open the app",
            WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = -4, inboxCount = 2),
        )
        assertNull(WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = 0, inboxCount = -1))
    }

    @Test
    fun theLineIsNotTheBody() {
        // The body holds symbols only (Round 6, decision 13); the line is a header text.
        val line = WaitingForApp.line(engineAttached = false, isRecording = false, reportedCount = 1, inboxCount = 0)!!

        assertNotEquals(CaptureNotificationContent.from(CaptureState.IDLE).title, line)
    }

    @Test
    fun theReportedCountIsKeptInAFileOfItsOwnThatNoBackupRuleNames() {
        // The backup rules are a whitelist (BackupRulesTest) naming only the Flutter preferences file.
        assertEquals("waiting_for_app", WaitingForAppCount.PREFERENCES)
        assertNotEquals(BackupPolicy.PREFERENCES_FILE, WaitingForAppCount.PREFERENCES)
    }

    @Test
    fun aNumberFromDartIsReadAsACountOrZero() {
        assertEquals(4, CaptureChannelCodec.decodeWaitingCount(4))
        assertEquals(4, CaptureChannelCodec.decodeWaitingCount(4L))
        assertEquals(0, CaptureChannelCodec.decodeWaitingCount(0))
        assertEquals(0, CaptureChannelCodec.decodeWaitingCount(-2))
        assertEquals(0, CaptureChannelCodec.decodeWaitingCount(null))
        assertEquals(0, CaptureChannelCodec.decodeWaitingCount("3"))
        assertEquals(0, CaptureChannelCodec.decodeWaitingCount(mapOf("count" to 3)))
    }

    @Test
    fun theMethodNamesMatchTheDartContract() {
        assertEquals("setWaitingForAppCount", CaptureChannelCodec.METHOD_SET_WAITING_FOR_APP_COUNT)
        assertEquals("waitedWithoutApp", CaptureChannelCodec.METHOD_WAITED_WITHOUT_APP)
    }
}
