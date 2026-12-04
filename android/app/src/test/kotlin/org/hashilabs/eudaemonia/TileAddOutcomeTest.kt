package org.hashilabs.eudaemonia

import android.app.StatusBarManager
import org.junit.Assert.assertEquals
import org.junit.Test

class TileAddOutcomeTest {

    private val refusalCodes = listOf(
        StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED,
        TileAddOutcome.DIALOG_DISMISSED,
    )

    private val errorCodes = listOf(
        StatusBarManager.TILE_ADD_REQUEST_ERROR_APP_NOT_IN_FOREGROUND,
        StatusBarManager.TILE_ADD_REQUEST_ERROR_BAD_COMPONENT,
        StatusBarManager.TILE_ADD_REQUEST_ERROR_MISMATCHED_PACKAGE,
        StatusBarManager.TILE_ADD_REQUEST_ERROR_NOT_CURRENT_USER,
        StatusBarManager.TILE_ADD_REQUEST_ERROR_NO_STATUS_BAR_SERVICE,
        StatusBarManager.TILE_ADD_REQUEST_ERROR_REQUEST_IN_PROGRESS,
        Int.MIN_VALUE,
        12345,
    )

    @Test
    fun addedAndAlreadyAddedDoNotDependOnTheDialog() {
        for (dialogShown in listOf(true, false)) {
            assertEquals(TileAddOutcome.ADDED,
                TileAddOutcome.from(StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED, dialogShown))
            assertEquals(TileAddOutcome.ALREADY_ADDED,
                TileAddOutcome.from(StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED, dialogShown))
        }
    }

    // user report 2026-12-04: a refusal after the dialog was shown is the user's, one without is Android's.
    @Test
    fun aRefusalAfterTheDialogWasShownIsNotAdded() {
        for (code in refusalCodes) {
            assertEquals("code $code", TileAddOutcome.NOT_ADDED, TileAddOutcome.from(code, dialogShown = true))
        }
    }

    @Test
    fun aRefusalWithoutADialogIsBlocked() {
        for (code in refusalCodes) {
            assertEquals("code $code", TileAddOutcome.BLOCKED, TileAddOutcome.from(code, dialogShown = false))
        }
    }

    @Test
    fun theRequestErrorsAndUnknownCodesAreUnavailableWhetherOrNotTheDialogShowed() {
        for (dialogShown in listOf(true, false)) {
            for (code in errorCodes) {
                assertEquals("code $code, dialogShown $dialogShown",
                    TileAddOutcome.UNAVAILABLE, TileAddOutcome.from(code, dialogShown))
            }
        }
    }

    @Test
    fun theWireStringsAreWhatDartExpects() {
        // user report 2026-12-04: "blocked" is new.
        assertEquals(
            listOf("added", "alreadyAdded", "notAdded", "blocked", "unavailable"),
            TileAddOutcome.values().map { it.wire },
        )
    }
}
