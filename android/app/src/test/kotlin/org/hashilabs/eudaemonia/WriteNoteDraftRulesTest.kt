package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The compose window is shown over the lock screen (user decision 2026-12-02). These tests pin that
 * text typed while the phone was unlocked is never shown there, and that no draft is ever dropped.
 */
class WriteNoteDraftRulesTest {

    private val both = WriteNoteDrafts(whileUnlocked = "private idea", whileLocked = "typed on the lock screen")

    @Test
    fun aLockedOpeningNeverShowsTheUnlockedDraft() {
        assertNull(WriteNoteDraftRules.textToShow(openedLocked = true, WriteNoteDrafts(whileUnlocked = "private idea")))
        assertEquals("typed on the lock screen", WriteNoteDraftRules.textToShow(openedLocked = true, both))
    }

    @Test
    fun anUnlockedOpeningShowsBothDrafts() {
        assertEquals("private idea\ntyped on the lock screen", WriteNoteDraftRules.textToShow(openedLocked = false, both))
        assertEquals(
            "typed on the lock screen",
            WriteNoteDraftRules.textToShow(openedLocked = false, WriteNoteDrafts(whileLocked = "typed on the lock screen")),
        )
        assertEquals(
            "private idea",
            WriteNoteDraftRules.textToShow(openedLocked = false, WriteNoteDrafts(whileUnlocked = "private idea")),
        )
    }

    @Test
    fun noDraftMeansAnEmptyField() {
        assertNull(WriteNoteDraftRules.textToShow(openedLocked = false, WriteNoteDrafts()))
        assertNull(WriteNoteDraftRules.textToShow(openedLocked = true, WriteNoteDrafts()))
        assertNull(WriteNoteDraftRules.textToShow(openedLocked = false, WriteNoteDrafts(whileUnlocked = "  ", whileLocked = "")))
    }

    @Test
    fun leavingALockedWindowKeepsTheTextForTheLockScreenAndTheUnlockedDraftUntouched() {
        val after = WriteNoteDraftRules.afterLeaving(openedLocked = true, stayedLocked = true, text = "more", drafts = both)

        assertEquals(WriteNoteDrafts(whileUnlocked = "private idea", whileLocked = "more"), after)
    }

    @Test
    fun leavingALockedWindowWithNothingTypedClearsOnlyTheLockScreenDraft() {
        val after = WriteNoteDraftRules.afterLeaving(openedLocked = true, stayedLocked = true, text = "  ", drafts = both)

        assertEquals(WriteNoteDrafts(whileUnlocked = "private idea", whileLocked = null), after)
    }

    @Test
    fun textFromAWindowThatWasUnlockedOnTheWayBecomesPrivateAndJoinsTheUnlockedDraft() {
        val after = WriteNoteDraftRules.afterLeaving(openedLocked = true, stayedLocked = false, text = "more", drafts = both)

        assertEquals(WriteNoteDrafts(whileUnlocked = "private idea\nmore", whileLocked = null), after)
        // It is not shown on the lock screen afterwards.
        assertNull(WriteNoteDraftRules.textToShow(openedLocked = true, after))
    }

    @Test
    fun leavingAnUnlockedWindowKeepsItsTextAsTheUnlockedDraftOnly() {
        // An unlocked opening showed both drafts, so the field is all there is.
        val after = WriteNoteDraftRules.afterLeaving(
            openedLocked = false,
            stayedLocked = false,
            text = "private idea\ntyped on the lock screen and more",
            drafts = both,
        )

        assertEquals(WriteNoteDrafts(whileUnlocked = "private idea\ntyped on the lock screen and more"), after)
        assertNull(WriteNoteDraftRules.textToShow(openedLocked = true, after))
    }

    @Test
    fun savingOrDiscardingOnTheLockScreenKeepsTheUnlockedDraft() {
        assertEquals(
            WriteNoteDrafts(whileUnlocked = "private idea"),
            WriteNoteDraftRules.afterClosing(openedLocked = true, both),
        )
    }

    @Test
    fun savingOrDiscardingWhileUnlockedLeavesNoDraft() {
        assertEquals(WriteNoteDrafts(), WriteNoteDraftRules.afterClosing(openedLocked = false, both))
    }
}
