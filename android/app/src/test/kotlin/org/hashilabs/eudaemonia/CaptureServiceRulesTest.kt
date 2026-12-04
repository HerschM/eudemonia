package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureServiceRulesTest {

    @Test
    fun theServiceLeavesOnlyWhenTheChoiceIsOffAndNothingIsRecording() {
        assertTrue(CaptureServiceRules.stopsWhenIdle(keepReady = false, isRecording = false))
        assertFalse(CaptureServiceRules.stopsWhenIdle(keepReady = false, isRecording = true))
        assertFalse(CaptureServiceRules.stopsWhenIdle(keepReady = true, isRecording = false))
        assertFalse(CaptureServiceRules.stopsWhenIdle(keepReady = true, isRecording = true))
    }

    @Test
    fun theIdleNotificationFollowsTheChoice() {
        assertTrue(CaptureServiceRules.postsIdleNotification(keepReady = true))
        assertFalse(CaptureServiceRules.postsIdleNotification(keepReady = false))
    }
}
