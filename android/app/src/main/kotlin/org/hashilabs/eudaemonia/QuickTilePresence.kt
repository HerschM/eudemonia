package org.hashilabs.eudaemonia

import android.content.Context
import android.util.Log

/**
 * Remembers whether our "Record" tile is in Quick Settings (user report 2026-12-04). Android offers
 * no way to ask, and after a few refused requests it answers every request with "not added" before
 * it even checks whether the tile is there, so the app keeps its own record: the tile is marked when
 * the system adds it, when it removes it, and whenever it is listening (which also covers a tile
 * added before this record existed). Stored in private preferences, one boolean under [KEY].
 */
object QuickTilePresence {
    private const val TAG = "QuickTilePresence"
    private const val PREFERENCES = "quick_tiles"
    private const val KEY = "record"

    fun markAdded(context: Context) = write(context, true)

    fun markRemoved(context: Context) = write(context, false)

    /** A failure to read counts as "not added". */
    fun isAdded(context: Context): Boolean = try {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getBoolean(KEY, false)
    } catch (e: Exception) {
        Log.w(TAG, "Unable to read whether the Record tile is added: ${e.message}")
        false
    }

    private fun write(context: Context, added: Boolean) {
        try {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putBoolean(KEY, added).apply()
        } catch (e: Exception) {
            Log.w(TAG, "Unable to remember that the Record tile is ${if (added) "added" else "removed"}: ${e.message}")
        }
    }
}
