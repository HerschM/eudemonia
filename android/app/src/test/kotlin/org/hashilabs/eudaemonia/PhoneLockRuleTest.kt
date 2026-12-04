package org.hashilabs.eudaemonia

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The capture notification changes form with the lock state (user decision 2026-12-04). */
class PhoneLockRuleTest {

    @Test
    fun theScreenGoingOffCountsAsLockedBeforeAndroidSaysSo() {
        assertTrue(PhoneLockRule.lockedAfter(PhoneLockEvent.SCREEN_OFF, keyguardLocked = false))
        assertTrue(PhoneLockRule.lockedAfter(PhoneLockEvent.SCREEN_OFF, keyguardLocked = true))
    }

    @Test
    fun theScreenComingOnTakesAndroidsAnswer() {
        assertTrue(PhoneLockRule.lockedAfter(PhoneLockEvent.SCREEN_ON, keyguardLocked = true))
        // No lock screen at all, or woken before the lock delay ran out.
        assertFalse(PhoneLockRule.lockedAfter(PhoneLockEvent.SCREEN_ON, keyguardLocked = false))
    }

    @Test
    fun unlockingAlwaysUnlocks() {
        assertFalse(PhoneLockRule.lockedAfter(PhoneLockEvent.USER_PRESENT, keyguardLocked = false))
        assertFalse(PhoneLockRule.lockedAfter(PhoneLockEvent.USER_PRESENT, keyguardLocked = true))
    }

    @Test
    fun onlyTheThreeSystemBroadcastsAreEvents() {
        assertEquals(PhoneLockEvent.SCREEN_OFF, PhoneLockRule.eventFor(Intent.ACTION_SCREEN_OFF))
        assertEquals(PhoneLockEvent.SCREEN_ON, PhoneLockRule.eventFor(Intent.ACTION_SCREEN_ON))
        assertEquals(PhoneLockEvent.USER_PRESENT, PhoneLockRule.eventFor(Intent.ACTION_USER_PRESENT))
        assertNull(PhoneLockRule.eventFor(Intent.ACTION_BOOT_COMPLETED))
        assertNull(PhoneLockRule.eventFor(null))
    }
}
