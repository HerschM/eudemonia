package org.hashilabs.eudaemonia

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the receiver does when the alarm goes off, and how Dart is told. */
class SynthesisWakeReceiverTest {

    private val steps = mutableListOf<String>()
    private val registered = mutableListOf<() -> Unit>()

    private fun listen(listener: () -> Unit) {
        registered.add(listener)
        SynthesisWakeEvents.addListener(listener)
    }

    @After
    fun noListenerIsLeftBehind() {
        // The registry is process-wide: nothing of one test may reach the next.
        registered.forEach(SynthesisWakeEvents::removeListener)
    }

    @Test
    fun withNoEngineItDoesNothing() {
        val handled = SynthesisWakeReceiver.handleWake(
            hasEngine = false,
            holdAwake = { steps.add("lock") },
            tellDart = { steps.add("dart") }
        )

        assertFalse(handled)
        assertEquals(emptyList<String>(), steps)
    }

    @Test
    fun withAnEngineItHoldsTheProcessorAwakeBeforeItTellsDart() {
        val handled = SynthesisWakeReceiver.handleWake(
            hasEngine = true,
            holdAwake = { steps.add("lock") },
            tellDart = { steps.add("dart") }
        )

        assertTrue(handled)
        assertEquals(listOf("lock", "dart"), steps)
    }

    @Test
    fun aWakeLockThatCannotBeTakenDoesNotKeepDartFromBeingTold() {
        val handled = SynthesisWakeReceiver.handleWake(
            hasEngine = true,
            holdAwake = { throw SecurityException("no wake lock") },
            tellDart = { steps.add("dart") }
        )

        assertTrue(handled)
        assertEquals(listOf("dart"), steps)
    }

    @Test
    fun theWakeLockIsBoundedAndHasItsOwnTag() {
        assertEquals("Eudae:synthesis-wake", SynthesisWakeReceiver.WAKE_LOCK_TAG)
        assertEquals(30_000L, SynthesisWakeReceiver.WAKE_LOCK_TIMEOUT_MS)
    }

    @Test
    fun theEngineIsAttachedWhileSomeoneListens() {
        assertFalse(SynthesisWakeEvents.hasListener())
        val listener: () -> Unit = { steps.add("told") }

        listen(listener)
        assertTrue(SynthesisWakeEvents.hasListener())
        SynthesisWakeEvents.notifyWake()
        assertEquals(listOf("told"), steps)

        SynthesisWakeEvents.removeListener(listener)
        assertFalse(SynthesisWakeEvents.hasListener())
        SynthesisWakeEvents.notifyWake()
        assertEquals(listOf("told"), steps)
    }

    @Test
    fun oneFailingListenerDoesNotKeepTheSignalFromTheOthers() {
        listen { throw IllegalStateException("engine gone") }
        listen { steps.add("told") }

        SynthesisWakeEvents.notifyWake()

        assertEquals(listOf("told"), steps)
    }
}
