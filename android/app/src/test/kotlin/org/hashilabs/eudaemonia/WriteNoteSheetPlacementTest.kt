package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Test

/** The compose window's card comes up with the keyboard as one piece and then stays on it. */
class WriteNoteSheetPlacementTest {

    @Test
    fun theSheetRestsOnTheKeyboardWhenItIsUp() {
        assertEquals(900, WriteNoteSheetPlacement.bottomInset(keyboard = 900, systemBars = 48))
    }

    @Test
    fun theSheetRestsOnTheNavigationBarWhenTheKeyboardIsAway() {
        assertEquals(48, WriteNoteSheetPlacement.bottomInset(keyboard = 0, systemBars = 48))
        assertEquals(0, WriteNoteSheetPlacement.bottomInset(keyboard = 0, systemBars = 0))
    }

    @Test
    fun atTheStartOfItsEntranceTheSheetIsItsOwnHeightBelowTheBottomEdge() {
        // Nothing of it shows: the keyboard has not risen yet and the sheet is a full height lower.
        assertEquals(300f, WriteNoteSheetPlacement.translationY(bottomInset = 0, sheetHeight = 300, entrance = 0f), 0.01f)
    }

    @Test
    fun halfwayItHasRisenWithTheKeyboard() {
        assertEquals(-300f, WriteNoteSheetPlacement.translationY(bottomInset = 450, sheetHeight = 300, entrance = 0.5f), 0.01f)
    }

    @Test
    fun onceEnteredItSitsExactlyOnTheKeyboard() {
        assertEquals(-900f, WriteNoteSheetPlacement.translationY(bottomInset = 900, sheetHeight = 300, entrance = 1f), 0.01f)
        // And follows it down to the navigation bar when the keyboard is closed.
        assertEquals(-48f, WriteNoteSheetPlacement.translationY(bottomInset = 48, sheetHeight = 300, entrance = 1f), 0.01f)
    }

    @Test
    fun anEntranceValueOutsideItsRangeIsClamped() {
        assertEquals(-900f, WriteNoteSheetPlacement.translationY(bottomInset = 900, sheetHeight = 300, entrance = 1.4f), 0.01f)
        assertEquals(300f, WriteNoteSheetPlacement.translationY(bottomInset = 0, sheetHeight = 300, entrance = -0.2f), 0.01f)
    }
}
