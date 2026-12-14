package org.hashilabs.eudaemonia

/**
 * The pure rules of [WriteNoteActivity]'s compose window and the notification's inline write field,
 * kept apart so they can be unit-tested.
 */
object WriteNoteRules {
    /** Save is enabled only while there is something other than whitespace to save. */
    fun canSave(text: CharSequence): Boolean = text.isNotBlank()

    /** Back or Cancel asks `Discard this thought?` first whenever closing would lose typed text. */
    fun asksBeforeClosing(text: CharSequence): Boolean = text.isNotBlank()

    /**
     * The note to save from the notification's inline field: the reply as typed, the same text the
     * compose window saves, or null when there is nothing to save.
     */
    fun noteFromReply(reply: CharSequence?): String? =
        if (reply != null && canSave(reply)) reply.toString() else null
}
