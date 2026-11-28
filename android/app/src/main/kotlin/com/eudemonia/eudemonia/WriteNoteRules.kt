package com.eudemonia.eudemonia

/** The pure rules of [WriteNoteActivity]'s compose window, kept apart so they can be unit-tested. */
object WriteNoteRules {
    /** Save is enabled only while there is something other than whitespace to save. */
    fun canSave(text: CharSequence): Boolean = text.isNotBlank()

    /** Back or Cancel asks `Discard this note?` first whenever closing would lose typed text. */
    fun asksBeforeClosing(text: CharSequence): Boolean = text.isNotBlank()
}
