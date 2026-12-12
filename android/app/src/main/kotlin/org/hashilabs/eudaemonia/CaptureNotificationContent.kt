package org.hashilabs.eudaemonia

/**
 * What the capture notification shows for a given [CaptureState]; pure so it can be unit-tested.
 *
 * The body holds symbols only (Round 6, decision 13): idle, a microphone and a pen side by side;
 * while recording, the running timer and a stop button.
 *
 * Writing from the notification depends on whether the phone is locked (user decision 2026-12-04,
 * second message of that day; it replaces "pen always shown, the idle tap writes" of the same
 * morning).
 *
 * Unlocked: no compose window is opened from the notification. Writing happens inside it, through
 * Android's inline field (Round 7, decision 3), which opens only from a notification action, shown
 * when the notification is expanded; the body shows the microphone alone and a tap opens the app.
 *
 * Locked: Android asks for unlock before the inline field, so the action is left out and the body
 * shows the pen beside the microphone. The pen opens the compose window over the lock screen;
 * Android lets only a notification's own tap open a window there, never a button inside it, so
 * the tap on the notification opens the compose window ([tapOpensWriting]) and the pen is drawn
 * without a tap of its own.
 *
 * While thoughts wait for the app (it was swiped away or Android closed it; Round 8, answer r8-03) the
 * idle notification also carries [headerText], a short line in its header ([WaitingForApp]). The body is
 * not touched, and a recording never carries it.
 */
data class CaptureNotificationContent(
    val title: String,
    /** Status sentence; null when the body shows symbols only. */
    val text: String?,
    val actionLabel: String,
    val isRecording: Boolean,
    /** Content description of the microphone (idle) or the stop button (recording). */
    val primaryDescription: String,
    /** Service action the microphone or stop button sends. */
    val action: String,
    /** Whether the pen that opens the native compose window is shown. */
    val showsWriteButton: Boolean,
    /** Content description of the pen; null while it is hidden. */
    val writeDescription: String?,
    /** Whether the notification carries the action that opens the inline write field. */
    val carriesWriteAction: Boolean,
    /** Whether a tap on the notification opens the compose window (idle on the lock screen) or the app. */
    val tapOpensWriting: Boolean,
    val usesChronometer: Boolean,
    /** Wall-clock start of the chronometer, or null to hide the timestamp. */
    val whenMs: Long?,
    /** Format of the running timer (`%s` is the elapsed time); null when idle. */
    val chronometerFormat: String?,
    /** The line in the notification's header while thoughts wait for the app; null while recording and otherwise. */
    val headerText: String? = null,
) {
    companion object {
        const val RECORD_DESCRIPTION = "Record a thought"
        const val WRITE_DESCRIPTION = "Write a thought"
        const val STOP_DESCRIPTION = "Stop and save the recording"

        /**
         * [phoneLocked]: a lock screen is in front (see [PhoneLockWatcher]). [waitingLine]: what [WaitingForApp]
         * says for an idle notification, null when nothing waits; a recording never carries it.
         */
        fun from(
            state: CaptureState,
            phoneLocked: Boolean = false,
            waitingLine: String? = null,
        ): CaptureNotificationContent =
            if (state.isRecording) {
                CaptureNotificationContent(
                    title = "Recording thought",
                    text = null,
                    actionLabel = "Stop & Save",
                    isRecording = true,
                    primaryDescription = STOP_DESCRIPTION,
                    action = ForegroundServiceCoordinator.ACTION_STOP_CAPTURE,
                    showsWriteButton = false,
                    writeDescription = null,
                    carriesWriteAction = false,
                    tapOpensWriting = false,
                    usesChronometer = true,
                    whenMs = state.startedAtMs,
                    chronometerFormat = CaptureLimits.RECORDING_CHRONOMETER_FORMAT,
                )
            } else {
                CaptureNotificationContent(
                    title = "Eudae",
                    text = null,
                    actionLabel = "Record Thought",
                    isRecording = false,
                    primaryDescription = RECORD_DESCRIPTION,
                    action = ForegroundServiceCoordinator.ACTION_START_CAPTURE,
                    showsWriteButton = phoneLocked,
                    writeDescription = if (phoneLocked) WRITE_DESCRIPTION else null,
                    // Inline reply exists on every supported version (minSdk 24, Android 7.0).
                    carriesWriteAction = !phoneLocked,
                    tapOpensWriting = phoneLocked,
                    usesChronometer = false,
                    whenMs = null,
                    chronometerFormat = null,
                    headerText = waitingLine,
                )
            }
    }
}
