package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class WrittenNoteSaverTest {

    @get:Rule
    val tmp = TemporaryFolder()

    private class RecordingHaptics : CaptureHaptics {
        var started = 0
        var stopped = 0
        override fun onCaptureStarted() {
            started++
        }
        override fun onCaptureStopped() {
            stopped++
        }
    }

    @Test
    fun savingCommitsTheTextConfirmsItAndTellsDart() {
        val dir = File(tmp.root, "written_note_inbox")
        val haptics = RecordingHaptics()
        var notified = 0
        val saver = WrittenNoteSaver(
            inbox = { WrittenNoteInbox(dir) },
            haptics = haptics,
            clock = { 1700000000123 },
            onSaved = { notified++ },
        )

        assertTrue(saver.save("  Buy a lamp  "))

        val committed = WrittenNoteInbox(dir).listCommitted()
        assertEquals(1, committed.size)
        assertEquals(1700000000123, committed[0].createdAtMs)
        assertEquals("  Buy a lamp  ", committed[0].file.readText(Charsets.UTF_8))
        // The "saved" double tick a finished recording gives, never the start tick.
        assertEquals(1, haptics.stopped)
        assertEquals(0, haptics.started)
        assertEquals(1, notified)
    }

    @Test
    fun aFailedWriteIsNotConfirmed() {
        // A file where the directory should be: nothing can be written there.
        val blocker = File(tmp.root, "written_note_inbox").apply { writeText("not a directory") }
        val haptics = RecordingHaptics()
        var notified = 0
        val saver = WrittenNoteSaver(
            inbox = { WrittenNoteInbox(blocker) },
            haptics = haptics,
            clock = { 1L },
            onSaved = { notified++ },
        )

        assertFalse(saver.save("A thought"))

        assertEquals(0, haptics.stopped)
        assertEquals(0, notified)
    }

    @Test
    fun anInboxThatCannotBeOpenedIsAFailedWrite() {
        val haptics = RecordingHaptics()
        var notified = 0
        val saver = WrittenNoteSaver(
            inbox = { throw IllegalStateException("no storage") },
            haptics = haptics,
            clock = { 1L },
            onSaved = { notified++ },
        )

        assertFalse(saver.save("A thought"))

        assertEquals(0, haptics.stopped)
        assertEquals(0, notified)
    }
}
