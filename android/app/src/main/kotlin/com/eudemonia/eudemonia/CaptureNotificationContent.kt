package com.eudemonia.eudemonia

/**
 * What the capture notification shows for a given [CaptureState]; pure so it can be unit-tested.
 *
 * The body holds symbols only (Round 6, decision 13): idle, a microphone and a pen side by side;
 * while recording, the running timer and a stop button.
 *
 * Writing from the notification uses Android's inline field (Round 7, decision 3). The field opens
 * only from a notification action, and actions show only when the notification is expanded, so
 * while idle the notification carries one write action; the collapsed body keeps its pen (which
 * opens the compose window) and the expanded body leaves the pen to the action underneath.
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
    val usesChronometer: Boolean,
    /** Wall-clock start of the chronometer, or null to hide the timestamp. */
    val whenMs: Long?,
    /** Format of the running timer (`%s` is the elapsed time); null when idle. */
    val chronometerFormat: String?,
) {
    /** The collapsed body shows no actions, so its pen stays wherever a pen is offered. */
    val collapsedShowsWriteButton: Boolean
        get() = showsWriteButton

    /** The expanded body shows the pen only when no write action is underneath, so never two pens. */
    val expandedShowsWriteButton: Boolean
        get() = showsWriteButton && !carriesWriteAction

    companion object {
        const val RECORD_DESCRIPTION = "Record a thought"
        const val WRITE_DESCRIPTION = "Write a thought"
        const val STOP_DESCRIPTION = "Stop and save the recording"

        fun from(state: CaptureState): CaptureNotificationContent =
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
                    usesChronometer = true,
                    whenMs = state.startedAtMs,
                    chronometerFormat = CaptureLimits.RECORDING_CHRONOMETER_FORMAT,
                )
            } else {
                CaptureNotificationContent(
                    title = "Eudemonia",
                    text = null,
                    actionLabel = "Record Thought",
                    isRecording = false,
                    primaryDescription = RECORD_DESCRIPTION,
                    action = ForegroundServiceCoordinator.ACTION_START_CAPTURE,
                    showsWriteButton = true,
                    writeDescription = WRITE_DESCRIPTION,
                    // Inline reply exists on every supported version (minSdk 24, Android 7.0).
                    carriesWriteAction = true,
                    usesChronometer = false,
                    whenMs = null,
                    chronometerFormat = null,
                )
            }
    }
}
