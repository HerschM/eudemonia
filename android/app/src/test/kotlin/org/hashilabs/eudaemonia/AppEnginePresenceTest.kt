package org.hashilabs.eudaemonia

import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Whether a Flutter engine is attached is what decides that the capture notification may say thoughts wait for the app. */
class AppEnginePresenceTest {

    private val first = Any()
    private val second = Any()

    @After
    fun detachEveryone() {
        AppEnginePresence.detach(first)
        AppEnginePresence.detach(second)
    }

    @Test
    fun noEngineAttachedByDefault() {
        assertFalse(AppEnginePresence.isAttached)
    }

    @Test
    fun anAttachedEngineIsSeenUntilItDetaches() {
        AppEnginePresence.attach(first)
        assertTrue(AppEnginePresence.isAttached)

        AppEnginePresence.detach(first)
        assertFalse(AppEnginePresence.isAttached)
    }

    @Test
    fun attachingTwiceIsOneEngine() {
        AppEnginePresence.attach(first)
        AppEnginePresence.attach(first)

        AppEnginePresence.detach(first)
        assertFalse(AppEnginePresence.isAttached)
    }

    @Test
    fun anEngineStaysSeenWhileAnotherOneDetaches() {
        // Two activities can overlap for a moment; the one that goes must not hide the one that stays.
        AppEnginePresence.attach(first)
        AppEnginePresence.attach(second)

        AppEnginePresence.detach(first)
        assertTrue(AppEnginePresence.isAttached)

        AppEnginePresence.detach(second)
        assertFalse(AppEnginePresence.isAttached)
    }

    @Test
    fun detachingOneThatNeverAttachedChangesNothing() {
        AppEnginePresence.attach(first)

        AppEnginePresence.detach(second)
        assertTrue(AppEnginePresence.isAttached)
    }
}
