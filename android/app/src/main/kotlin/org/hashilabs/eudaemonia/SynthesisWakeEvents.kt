package org.hashilabs.eudaemonia

import android.util.Log
import java.util.concurrent.CopyOnWriteArraySet

/**
 * Process-wide signal that the alarm of [SynthesisWakeAlarm] went off (sent by [SynthesisWakeReceiver]).
 * [MainActivity] listens while its Flutter engine is attached and forwards it to Dart. Someone listening
 * is therefore also how the receiver knows an engine is alive: with none, nothing can run the check.
 */
object SynthesisWakeEvents {
    private val listeners = CopyOnWriteArraySet<() -> Unit>()

    fun addListener(listener: () -> Unit) {
        listeners.add(listener)
    }

    fun removeListener(listener: () -> Unit) {
        listeners.remove(listener)
    }

    /** True while a Flutter engine is attached. */
    fun hasListener(): Boolean = listeners.isNotEmpty()

    /** Called on the main thread. One failing listener does not keep the signal from the others. */
    fun notifyWake() {
        for (listener in listeners) {
            try {
                listener()
            } catch (e: Exception) {
                Log.w("SynthesisWakeEvents", "A wake listener failed: ${e.message}")
            }
        }
    }
}
