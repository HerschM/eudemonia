package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureNotificationContentTest {

    @Test
    fun idleOffersRecordAction() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))

        assertEquals("Eudae", content.title)
        // Round 6, decision 13: the idle notification shows two symbols and no sentence
        // (was "Tap Record to capture a thought" and a "Record" text button).
        assertNull(content.text)
        assertEquals("Record Thought", content.actionLabel)
        assertEquals("Record a thought", content.primaryDescription)
        assertEquals(ForegroundServiceCoordinator.ACTION_START_CAPTURE, content.action)
        assertFalse(content.usesChronometer)
        assertNull(content.whenMs)
        assertNull(content.chronometerFormat)
    }

    @Test
    fun recordingOffersStopActionWithChronometerFromStartTime() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = true, startedAtMs = 1234L))

        assertEquals("Recording thought", content.title)
        assertEquals("Stop & Save", content.actionLabel)
        // Round 6, decision 13: the stop button is a symbol; its label is now its content description.
        assertEquals("Stop and save the recording", content.primaryDescription)
        assertEquals(ForegroundServiceCoordinator.ACTION_STOP_CAPTURE, content.action)
        assertTrue(content.usesChronometer)
        assertEquals(1234L, content.whenMs)
    }

    @Test
    fun recordingShowsNoPen() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = true, startedAtMs = 1234L))

        assertFalse(content.showsWriteButton)
        assertNull(content.writeDescription)
        assertTrue(content.isRecording)
    }

    // User decision 2026-12-04 (second message; replaces Round 7's "collapsed keeps the pen" and the
    // same morning's "pen always shown, the idle tap writes"): unlocked, the notification opens no
    // compose window, writing is the inline field; on the lock screen, where that field asks for
    // unlock, the pen opens the compose window.

    @Test
    fun unlockedIdleWritesThroughTheInlineFieldOnly() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null), phoneLocked = false)

        assertTrue(content.carriesWriteAction)
        assertFalse(content.showsWriteButton)
        assertNull(content.writeDescription)
        assertFalse(content.isRecording)
    }

    @Test
    fun unlockedIdleTapOpensTheApp() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null), phoneLocked = false)

        assertFalse(content.tapOpensWriting)
    }

    @Test
    fun lockedIdleShowsThePenBesideTheMicrophone() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null), phoneLocked = true)

        assertTrue(content.showsWriteButton)
        assertEquals("Write a thought", content.writeDescription)
        assertEquals("Record a thought", content.primaryDescription)
        assertEquals(ForegroundServiceCoordinator.ACTION_START_CAPTURE, content.action)
    }

    @Test
    fun lockedIdleTapOpensTheComposeWindow() {
        // Only the notification's own tap can open a window over the lock screen.
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null), phoneLocked = true)

        assertTrue(content.tapOpensWriting)
    }

    @Test
    fun lockedIdleLeavesOutTheInlineFieldThatWouldAskForUnlock() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null), phoneLocked = true)

        assertFalse(content.carriesWriteAction)
    }

    @Test
    fun anUnknownLockStateCountsAsUnlocked() {
        val idle = CaptureState(isRecording = false, startedAtMs = null)

        assertEquals(CaptureNotificationContent.from(idle, phoneLocked = false), CaptureNotificationContent.from(idle))
    }

    @Test
    fun recordingIsTheSameLockedOrUnlocked() {
        val recording = CaptureState(isRecording = true, startedAtMs = 1234L)
        val unlocked = CaptureNotificationContent.from(recording, phoneLocked = false)

        assertEquals(unlocked, CaptureNotificationContent.from(recording, phoneLocked = true))
        assertFalse(unlocked.showsWriteButton)
        assertNull(unlocked.writeDescription)
        assertFalse(unlocked.carriesWriteAction)
        // The tap opens the app while recording, as before.
        assertFalse(unlocked.tapOpensWriting)
        assertTrue(unlocked.isRecording)
    }

    @Test
    fun recordingTimerShowsTheLimit() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = true, startedAtMs = 1234L))

        assertEquals("Recording %s / 5:00", content.chronometerFormat)
        assertEquals("Recording 1:30 / 5:00", String.format(content.chronometerFormat!!, "1:30"))
    }

    // Round 8, answer r8-03 (user, 2026-12-12): while thoughts wait for the app, the idle notification says
    // so in its header. The body stays symbols only (Round 6, decision 13).

    private val waiting = "2 thoughts wait: open the app"

    @Test
    fun idleCarriesTheWaitingLineInItsHeader() {
        val content = CaptureNotificationContent.from(CaptureState.IDLE, waitingLine = waiting)

        assertEquals(waiting, content.headerText)
        // Not in the body: no sentence there.
        assertNull(content.text)
    }

    @Test
    fun idleCarriesItLockedAndUnlocked() {
        for (locked in listOf(false, true)) {
            val content = CaptureNotificationContent.from(CaptureState.IDLE, phoneLocked = locked, waitingLine = waiting)

            assertEquals("locked $locked", waiting, content.headerText)
        }
    }

    @Test
    fun theLineChangesNothingElseOfTheIdleNotification() {
        for (locked in listOf(false, true)) {
            val without = CaptureNotificationContent.from(CaptureState.IDLE, phoneLocked = locked)
            val with = CaptureNotificationContent.from(CaptureState.IDLE, phoneLocked = locked, waitingLine = waiting)

            assertEquals("locked $locked", without, with.copy(headerText = null))
        }
    }

    @Test
    fun idleWithoutALineHasNoHeaderText() {
        assertNull(CaptureNotificationContent.from(CaptureState.IDLE).headerText)
        assertNull(CaptureNotificationContent.from(CaptureState.IDLE, phoneLocked = true).headerText)
    }

    @Test
    fun recordingNeverCarriesItLockedOrUnlocked() {
        val recording = CaptureState(isRecording = true, startedAtMs = 1234L)
        for (locked in listOf(false, true)) {
            val content = CaptureNotificationContent.from(recording, phoneLocked = locked, waitingLine = waiting)

            assertNull("locked $locked", content.headerText)
            assertEquals("locked $locked", CaptureNotificationContent.from(recording, phoneLocked = locked), content)
        }
    }

    @Test
    fun noTextMentionsVolumeButtonsOrBackgroundListener() {
        val all = listOf(
            CaptureNotificationContent.from(CaptureState(false, null)),
            CaptureNotificationContent.from(CaptureState(false, null), phoneLocked = true),
            CaptureNotificationContent.from(CaptureState(true, 1L)),
        ).flatMap { listOf(it.title, it.text, it.actionLabel, it.primaryDescription, it.writeDescription) } +
            listOf(CaptureNotificationFactory.CHANNEL_NAME, CaptureNotificationFactory.CHANNEL_DESCRIPTION)

        for (text in all.filterNotNull()) {
            assertFalse(text, text.contains("volume", ignoreCase = true))
            assertFalse(text, text.contains("listener", ignoreCase = true))
        }
    }
}
