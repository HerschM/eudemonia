package org.hashilabs.eudaemonia

import android.content.Context
import android.util.Log

/**
 * Saves one typed note the same way from every place a note is written ([WriteNoteActivity] and
 * the notification's inline field, [WrittenNoteReplyReceiver]): commits it to the
 * [WrittenNoteInbox], confirms it with the native "saved" haptic (AGENTS.md 4.B) and tells a live
 * Flutter engine through [WrittenNoteEvents]. Needs no Flutter engine; the write is a few bytes.
 */
class WrittenNoteSaver(
    /** Resolved at save time, so a failure to open the inbox is a failed save like any other. */
    private val inbox: () -> WrittenNoteInbox,
    private val haptics: CaptureHaptics,
    private val clock: () -> Long = System::currentTimeMillis,
    private val onSaved: () -> Unit = WrittenNoteEvents::notifySaved,
) {
    companion object {
        private const val TAG = "WrittenNoteSaver"

        fun forContext(context: Context): WrittenNoteSaver {
            val appContext = context.applicationContext ?: context
            return WrittenNoteSaver(
                inbox = { WrittenNoteInbox(WrittenNoteInbox.directory(appContext)) },
                haptics = VibratorCaptureHaptics(appContext),
            )
        }
    }

    /** Called on the main thread. Returns false when the note could not be written; nothing is confirmed then. */
    fun save(text: String): Boolean {
        val saved = try {
            inbox().save(text, clock())
        } catch (e: Exception) {
            Log.e(TAG, "Unable to save the written note: ${e.message}")
            null
        }
        if (saved == null) return false
        // The same "saved" double tick a finished recording gives, fired natively (AGENTS.md 4.B).
        haptics.onCaptureStopped()
        onSaved()
        return true
    }
}
