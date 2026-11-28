package com.eudemonia.eudemonia

/**
 * What the capture notification shows for a given [CaptureState]; pure so it can be unit-tested.
 *
 * The body holds symbols only (Round 6, decision 13): idle, a microphone and a pen side by side;
 * while recording, the running timer and a stop button.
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
    val usesChronometer: Boolean,
    /** Wall-clock start of the chronometer, or null to hide the timestamp. */
    val whenMs: Long?,
    /** Format of the running timer (`%s` is the elapsed time); null when idle. */
    val chronometerFormat: String?,
) {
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
                    usesChronometer = false,
                    whenMs = null,
                    chronometerFormat = null,
                )
            }
    }
}
