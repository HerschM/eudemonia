package org.hashilabs.eudaemonia

/** Message shapes of the `org.hashilabs.eudaemonia/capture` method channel. */
object CaptureChannelCodec {
    const val METHOD_ON_STATE_CHANGED = "onStateChanged"
    const val METHOD_ON_CAPTURE_SAVED = "onCaptureSaved"

    /** A note typed in [WriteNoteActivity] is waiting in the [WrittenNoteInbox]; no arguments. */
    const val METHOD_ON_WRITTEN_NOTE_SAVED = "onWrittenNoteSaved"

    /**
     * Dart tells native code how many thoughts the open app will still process by itself (the one argument,
     * an int); it is what the capture notification adds to its inboxes while no engine is attached
     * ([WaitingForApp]).
     */
    const val METHOD_SET_WAITING_FOR_APP_COUNT = "setWaitingForAppCount"

    /** Dart asks how many thoughts had waited for the app when this engine attached; answers an int. */
    const val METHOD_WAITED_WITHOUT_APP = "waitedWithoutApp"

    /** The count Dart sent: a number from zero up, anything else (negative, missing, not a number) is 0. */
    fun decodeWaitingCount(arguments: Any?): Int = (arguments as? Number)?.toInt()?.coerceAtLeast(0) ?: 0

    /** Every state carries the recording length limit, so Dart can show it next to its timer. */
    fun encodeState(state: CaptureState): Map<String, Any?> =
        mapOf(
            "isRecording" to state.isRecording,
            "startedAtMs" to state.startedAtMs,
            "maxDurationMs" to CaptureLimits.MAX_RECORDING_MS,
        )

    fun encodeSaved(capture: SavedCapture): Map<String, Any> =
        mapOf("path" to capture.file.absolutePath, "startedAtMs" to capture.startedAtMs)

    fun encodeCommitted(capture: CommittedCapture): Map<String, Any> =
        mapOf("path" to capture.file.absolutePath, "startedAtMs" to capture.startedAtMs)
}
