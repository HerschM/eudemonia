package org.hashilabs.eudaemonia

import android.app.StatusBarManager
import org.junit.Assert.assertEquals
import org.junit.Test

class TileAddOutcomeTest {

    @Test
    fun theSystemResultCodesMapToTheOutcomes() {
        assertEquals(TileAddOutcome.ADDED,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED))
        assertEquals(TileAddOutcome.ALREADY_ADDED,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED))
        assertEquals(TileAddOutcome.NOT_ADDED,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED))
        assertEquals(TileAddOutcome.NOT_ADDED,
            TileAddOutcome.fromResultCode(TileAddOutcome.DIALOG_DISMISSED))
    }

    @Test
    fun theRequestErrorsAndUnknownCodesAreUnavailable() {
        assertEquals(TileAddOutcome.UNAVAILABLE,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_ERROR_APP_NOT_IN_FOREGROUND))
        assertEquals(TileAddOutcome.UNAVAILABLE,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_ERROR_BAD_COMPONENT))
        assertEquals(TileAddOutcome.UNAVAILABLE,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_ERROR_MISMATCHED_PACKAGE))
        assertEquals(TileAddOutcome.UNAVAILABLE,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_ERROR_NOT_CURRENT_USER))
        assertEquals(TileAddOutcome.UNAVAILABLE,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_ERROR_NO_STATUS_BAR_SERVICE))
        assertEquals(TileAddOutcome.UNAVAILABLE,
            TileAddOutcome.fromResultCode(StatusBarManager.TILE_ADD_REQUEST_ERROR_REQUEST_IN_PROGRESS))
        assertEquals(TileAddOutcome.UNAVAILABLE, TileAddOutcome.fromResultCode(Int.MIN_VALUE))
        assertEquals(TileAddOutcome.UNAVAILABLE, TileAddOutcome.fromResultCode(12345))
    }

    @Test
    fun theWireStringsAreWhatDartExpects() {
        assertEquals(
            listOf("added", "alreadyAdded", "notAdded", "unavailable"),
            TileAddOutcome.values().map { it.wire },
        )
    }
}
