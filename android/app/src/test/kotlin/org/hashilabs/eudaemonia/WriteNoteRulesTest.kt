package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WriteNoteRulesTest {

    @Test
    fun saveIsDisabledWhileTheTextIsBlank() {
        assertFalse(WriteNoteRules.canSave(""))
        assertFalse(WriteNoteRules.canSave("   "))
        assertFalse(WriteNoteRules.canSave(" \n\t "))
    }

    @Test
    fun saveIsEnabledOnceThereIsAnyText() {
        assertTrue(WriteNoteRules.canSave("a"))
        assertTrue(WriteNoteRules.canSave("  Buy a lamp  "))
    }

    @Test
    fun closingWithTextAsksFirst() {
        assertTrue(WriteNoteRules.asksBeforeClosing("Half a thought"))
    }

    @Test
    fun aReplyFromTheNotificationIsSavedAsTyped() {
        // Same treatment as the compose window: the text as typed, not trimmed.
        assertEquals("  Buy a lamp  ", WriteNoteRules.noteFromReply("  Buy a lamp  "))
        assertEquals("a", WriteNoteRules.noteFromReply("a"))
    }

    @Test
    fun aBlankOrMissingReplyIsNotSaved() {
        assertNull(WriteNoteRules.noteFromReply(null))
        assertNull(WriteNoteRules.noteFromReply(""))
        assertNull(WriteNoteRules.noteFromReply(" \n\t "))
    }

    @Test
    fun closingWithNothingTypedClosesAtOnce() {
        assertFalse(WriteNoteRules.asksBeforeClosing(""))
        assertFalse(WriteNoteRules.asksBeforeClosing("  \n "))
    }
}
