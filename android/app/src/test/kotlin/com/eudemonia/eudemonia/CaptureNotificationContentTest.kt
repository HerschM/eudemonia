package com.eudemonia.eudemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureNotificationContentTest {

    @Test
    fun idleOffersRecordAction() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))

        assertEquals("Eudemonia", content.title)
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
    fun idleOffersThePenBesideTheMicrophone() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))

        assertTrue(content.showsWriteButton)
        assertEquals("Write a thought", content.writeDescription)
        assertFalse(content.isRecording)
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

    @Test
    fun idleCarriesTheInlineWriteAction() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))

        // Round 7, decision 3: writing from the notification uses Android's inline field.
        assertTrue(content.carriesWriteAction)
    }

    @Test
    fun recordingCarriesNoWriteAction() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = true, startedAtMs = 1234L))

        assertFalse(content.carriesWriteAction)
    }

    @Test
    fun collapsedViewKeepsThePenWhileIdle() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))

        // A collapsed notification shows no actions, so its pen still opens the compose window.
        assertTrue(content.collapsedShowsWriteButton)
    }

    @Test
    fun expandedViewShowsOnlyTheMicrophoneWhenTheWriteActionIsPresent() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))

        // Round 7, decision 3: the pen is the action underneath, so the expanded body never shows a second one.
        assertFalse(content.expandedShowsWriteButton)
    }

    @Test
    fun expandedViewKeepsThePenWhenTheWriteActionIsAbsent() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = false, startedAtMs = null))
            .copy(carriesWriteAction = false)

        assertTrue(content.expandedShowsWriteButton)
        assertTrue(content.collapsedShowsWriteButton)
    }

    @Test
    fun recordingShowsNoPenInEitherView() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = true, startedAtMs = 1234L))

        assertFalse(content.collapsedShowsWriteButton)
        assertFalse(content.expandedShowsWriteButton)
    }

    @Test
    fun recordingTimerShowsTheLimit() {
        val content = CaptureNotificationContent.from(CaptureState(isRecording = true, startedAtMs = 1234L))

        assertEquals("Recording %s / 5:00", content.chronometerFormat)
        assertEquals("Recording 1:30 / 5:00", String.format(content.chronometerFormat!!, "1:30"))
    }

    @Test
    fun noTextMentionsVolumeButtonsOrBackgroundListener() {
        val all = listOf(
            CaptureNotificationContent.from(CaptureState(false, null)),
            CaptureNotificationContent.from(CaptureState(true, 1L)),
        ).flatMap { listOf(it.title, it.text, it.actionLabel, it.primaryDescription, it.writeDescription) } +
            listOf(CaptureNotificationFactory.CHANNEL_NAME, CaptureNotificationFactory.CHANNEL_DESCRIPTION)

        for (text in all.filterNotNull()) {
            assertFalse(text, text.contains("volume", ignoreCase = true))
            assertFalse(text, text.contains("listener", ignoreCase = true))
        }
    }
}
