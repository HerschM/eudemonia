package org.hashilabs.eudaemonia

import android.app.StatusBarManager

/**
 * What the system answered when the app asked to add its Record tile to Quick Settings, as the
 * Settings screen needs to tell it (user report 2026-12-04: a tap on a tile already in Quick
 * Settings looked dead because Android shows no dialog and the answer was ignored). Pure so it can
 * be unit-tested; [wire] is what the capture channel sends to Dart.
 */
enum class TileAddOutcome(val wire: String) {
    ADDED("added"),
    ALREADY_ADDED("alreadyAdded"),
    /** The user declined, or dismissed the system dialog. */
    NOT_ADDED("notAdded"),
    /**
     * Android answered "not added" without showing its dialog: after a few refusals it stops asking
     * and answers every request at once (user report 2026-12-04). Only the user can add the tile then.
     */
    BLOCKED("blocked"),
    /** The system could not ask: before Android 13, a missing service, or one of the request errors. */
    UNAVAILABLE("unavailable");

    companion object {
        /**
         * `StatusBarManager.TILE_ADD_REQUEST_RESULT_DIALOG_DISMISSED`, the answer when the user closes
         * the system dialog without choosing. The constant is `@hide`, so it is not in the SDK.
         */
        const val DIALOG_DISMISSED = 3

        /**
         * [dialogShown] tells a refusal by the user (the dialog took the focus) from Android's
         * refusal to ask at all.
         */
        fun from(code: Int, dialogShown: Boolean): TileAddOutcome = when (code) {
            StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> ADDED
            StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> ALREADY_ADDED
            StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED,
            DIALOG_DISMISSED -> if (dialogShown) NOT_ADDED else BLOCKED
            else -> UNAVAILABLE
        }
    }
}
