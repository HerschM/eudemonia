package org.hashilabs.eudaemonia

/**
 * What [CaptureReadinessPreference] means for the capture service (user report 2026-12-04). Pure so it
 * can be unit-tested.
 */
object CaptureServiceRules {
    /** With the choice off the service exists only for a recording; once none runs it leaves. */
    fun stopsWhenIdle(keepReady: Boolean, isRecording: Boolean): Boolean = !keepReady && !isRecording

    /** The Record notification that is shown without a recording belongs to the choice being on. */
    fun postsIdleNotification(keepReady: Boolean): Boolean = keepReady
}
