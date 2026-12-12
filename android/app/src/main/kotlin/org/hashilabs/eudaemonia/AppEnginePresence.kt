package org.hashilabs.eudaemonia

import java.util.concurrent.CopyOnWriteArraySet

/**
 * Process-wide: whether a Flutter engine is attached, so whether the app's Dart code is alive to
 * transcribe recordings and write notes. [MainActivity] attaches in `configureFlutterEngine` and
 * detaches in `onDestroy`, the two places it adds and removes its listeners of [SynthesisWakeEvents],
 * which stay as they are. Read by [WaitingForApp]: with no engine, thoughts saved from the
 * notification wait until the app is opened (Round 8, answer r8-03).
 *
 * Kept by owner, not as one boolean: two activities can overlap for a moment, and the one that goes
 * must not say there is no engine while the other one has it. The owner is a token the activity
 * keeps, never the activity itself, so nothing here holds a screen.
 */
object AppEnginePresence {
    private val owners = CopyOnWriteArraySet<Any>()

    val isAttached: Boolean
        get() = owners.isNotEmpty()

    fun attach(owner: Any) {
        owners.add(owner)
    }

    fun detach(owner: Any) {
        owners.remove(owner)
    }
}
