package org.hashilabs.eudaemonia

import android.content.Context
import android.util.Log

/**
 * What the idle capture notification says while thoughts wait for the app (Round 8, answer r8-03 of the
 * user, 2026-12-12). Transcribing and writing notes run only while the app's Flutter engine is alive;
 * with the app swiped away, or Android having restarted only the capture service, a thought saved from
 * the notification waits until the app is opened. The user decided to leave that as it is for this
 * release and to say so: the notification carries a short header text then, never in its body (symbols
 * only, Round 6, decision 13).
 *
 * The number of waiting thoughts is what the app last reported it would still process by itself
 * ([WaitingForAppCount]) plus the recordings and the written notes committed in the two inboxes that no
 * engine has taken yet.
 */
object WaitingForApp {
    private const val TAG = "WaitingForApp"

    /** The header text for [count] waiting thoughts; null for none. */
    fun text(count: Int): String? = when {
        count <= 0 -> null
        count == 1 -> "1 thought waits: open the app"
        else -> "$count thoughts wait: open the app"
    }

    /**
     * The line, or null in every other case: with an engine attached the app takes the thoughts, and while
     * recording the notification shows the timer. Counts below zero are no thoughts.
     */
    fun line(engineAttached: Boolean, isRecording: Boolean, reportedCount: Int, inboxCount: Int): String? {
        if (engineAttached || isRecording) return null
        return text(reportedCount.coerceAtLeast(0) + inboxCount.coerceAtLeast(0))
    }

    /**
     * The line for the notification built now. Reads nothing while recording or with an engine attached:
     * the inboxes are listed only for an idle notification with no engine (AGENTS.md 4.A). A reading error
     * is no line, never a crash.
     */
    fun currentLine(context: Context, isRecording: Boolean): String? {
        if (isRecording || AppEnginePresence.isAttached) return null
        return try {
            line(
                engineAttached = false,
                isRecording = false,
                reportedCount = WaitingForAppCount.reported(context),
                inboxCount = inboxCount(context),
            )
        } catch (e: Exception) {
            Log.w(TAG, "Unable to read how many thoughts wait for the app: ${e.message}")
            null
        }
    }

    /**
     * How many thoughts wait for the app now, whatever is attached: what [currentLine] would count. Taken
     * by [MainActivity] just before its engine attaches, so Dart can tell that thoughts had waited. A reading
     * error is 0.
     */
    fun waitingCount(context: Context): Int = try {
        WaitingForAppCount.reported(context) + inboxCount(context)
    } catch (e: Exception) {
        Log.w(TAG, "Unable to count the thoughts that waited for the app: ${e.message}")
        0
    }

    /** Recordings and written notes committed and not yet taken by an engine. */
    private fun inboxCount(context: Context): Int =
        CaptureInbox(CaptureCore.inboxDirectory(context)).listCommitted().size +
            WrittenNoteInbox(WrittenNoteInbox.directory(context)).listCommitted().size
}

/**
 * How many thoughts the open app told native code it will still process by itself (recordings to be
 * transcribed with a speech model ready, thoughts waiting for Synthesis with a writing model ready; never
 * a failed one). Dart reports each change over the capture channel (`setWaitingForAppCount`); it is what
 * remains when the app goes away. Stored in private preferences of its own, as [CaptureReadinessPreference]
 * stores its choice. That file is in no backup rule (they name only the Flutter preferences file,
 * `BackupRulesTest`): a count from another phone would be false here.
 */
object WaitingForAppCount {
    private const val TAG = "WaitingForAppCount"

    /** A file of its own, not the Flutter one, which the backup rules do include. */
    const val PREFERENCES = "waiting_for_app"
    private const val KEY = "reported_count"

    /** A failure to read counts as nothing reported. */
    fun reported(context: Context): Int = try {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getInt(KEY, 0).coerceAtLeast(0)
    } catch (e: Exception) {
        Log.w(TAG, "Unable to read the reported count: ${e.message}")
        0
    }

    fun set(context: Context, count: Int) {
        try {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit()
                .putInt(KEY, count.coerceAtLeast(0)).apply()
        } catch (e: Exception) {
            Log.w(TAG, "Unable to remember the reported count $count: ${e.message}")
        }
    }
}
