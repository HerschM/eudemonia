package org.hashilabs.eudaemonia

import android.app.StatusBarManager

/**
 * What the system answered when the app asked to add one of its Quick Settings tiles, as the
 * Settings screen needs to tell it (user report 2026-12-04: a tap on a tile already in Quick
 * Settings looked dead because Android shows no dialog and the answer was ignored). Pure so it can
 * be unit-tested; [wire] is what the capture channel sends to Dart.
 */
enum class TileAddOutcome(val wire: String) {
    ADDED("added"),
    ALREADY_ADDED("alreadyAdded"),
    /** The user declined, or dismissed the system dialog. */
    NOT_ADDED("notAdded"),
    /** The system could not ask: before Android 13, a missing service, or one of the request errors. */
    UNAVAILABLE("unavailable");

    companion object {
        /**
         * `StatusBarManager.TILE_ADD_REQUEST_RESULT_DIALOG_DISMISSED`, the answer when the user closes
         * the system dialog without choosing. The constant is `@hide`, so it is not in the SDK.
         */
        const val DIALOG_DISMISSED = 3

        fun fromResultCode(code: Int): TileAddOutcome = when (code) {
            StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> ADDED
            StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> ALREADY_ADDED
            StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED,
            DIALOG_DISMISSED -> NOT_ADDED
            else -> UNAVAILABLE
        }
    }
}
