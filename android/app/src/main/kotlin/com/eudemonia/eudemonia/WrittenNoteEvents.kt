package com.eudemonia.eudemonia

import android.util.Log
import java.util.concurrent.CopyOnWriteArraySet

/**
 * Process-wide signal that [WriteNoteActivity] has committed a note to the [WrittenNoteInbox].
 * [MainActivity] listens while its Flutter engine is attached and forwards it to Dart; with no
 * engine nobody listens and the note waits in the inbox until Dart's next scan.
 */
object WrittenNoteEvents {
    private val listeners = CopyOnWriteArraySet<() -> Unit>()

    fun addListener(listener: () -> Unit) {
        listeners.add(listener)
    }

    fun removeListener(listener: () -> Unit) {
        listeners.remove(listener)
    }

    /** Called on the main thread. One failing listener does not keep the signal from the others. */
    fun notifySaved() {
        for (listener in listeners) {
            try {
                listener()
            } catch (e: Exception) {
                Log.w("WrittenNoteEvents", "A written-note listener failed: ${e.message}")
            }
        }
    }
}
