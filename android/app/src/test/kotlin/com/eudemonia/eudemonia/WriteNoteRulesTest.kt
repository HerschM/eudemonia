package com.eudemonia.eudemonia

import org.junit.Assert.assertFalse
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
    fun closingWithNothingTypedClosesAtOnce() {
        assertFalse(WriteNoteRules.asksBeforeClosing(""))
        assertFalse(WriteNoteRules.asksBeforeClosing("  \n "))
    }
}
