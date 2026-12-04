package org.hashilabs.eudaemonia

/**
 * The two drafts [WriteNoteActivity] keeps: text left behind while the phone was unlocked, and text
 * left behind in a window that was open over the lock screen the whole time.
 */
data class WriteNoteDrafts(val whileUnlocked: String? = null, val whileLocked: String? = null)

/**
 * Which draft the compose window shows and where it keeps text that is left behind; pure so it can
 * be unit-tested.
 *
 * The window can be opened over the lock screen (user decision 2026-12-02), where anyone holding the
 * phone can read what it shows. Text typed while the phone was unlocked is therefore never shown
 * there: it waits for the next unlocked opening. Text typed on the lock screen was visible there
 * already and may be shown there again. Nothing is ever dropped: an unlocked opening shows both.
 */
object WriteNoteDraftRules {

    /** The text a freshly opened window starts with, or null for an empty field. */
    fun textToShow(openedLocked: Boolean, drafts: WriteNoteDrafts): String? =
        if (openedLocked) clean(drafts.whileLocked) else join(drafts.whileUnlocked, drafts.whileLocked)

    /**
     * The drafts after the window went to the background with [text] in its field.
     * [stayedLocked] is true only when the phone was locked from opening to leaving.
     */
    fun afterLeaving(
        openedLocked: Boolean,
        stayedLocked: Boolean,
        text: String,
        drafts: WriteNoteDrafts,
    ): WriteNoteDrafts = when {
        // The field held only the lock-screen draft; the unlocked one was never shown and is kept.
        openedLocked && stayedLocked -> drafts.copy(whileLocked = clean(text))
        // Unlocked on the way: the text is private from now on and joins the unlocked draft.
        openedLocked -> WriteNoteDrafts(whileUnlocked = join(drafts.whileUnlocked, text))
        // An unlocked opening showed both drafts, so the field is all there is.
        else -> WriteNoteDrafts(whileUnlocked = clean(text))
    }

    /** The drafts after Save or Discard: what the field was showing is gone, the rest is kept. */
    fun afterClosing(openedLocked: Boolean, drafts: WriteNoteDrafts): WriteNoteDrafts =
        if (openedLocked) drafts.copy(whileLocked = null) else WriteNoteDrafts()

    private fun clean(text: String?): String? = text?.takeIf { it.isNotBlank() }

    private fun join(first: String?, second: String?): String? =
        listOfNotNull(clean(first), clean(second)).joinToString("\n").takeIf { it.isNotEmpty() }
}
