package org.hashilabs.eudaemonia

/** What the Quick Settings tile shows and does for a [CaptureState]; pure so it can be unit-tested. */
data class CaptureTileState(
    val active: Boolean,
    val label: String,
    val subtitle: String,
    /** Service action a tap sends. */
    val action: String,
    /** False when a tap cannot record: the tile is drawn greyed out and does nothing. */
    val available: Boolean = true,
) {
    companion object {
        /**
         * [keepReady] is the user's choice `Keep capture ready in the background`. With it off no
         * capture service is running, and Android refuses the microphone to a service that a tile
         * starts from the background (seen on Android 16, 2026-12-04: "started from background can
         * not have … microphone access"), so the tile cannot start a recording then. A recording
         * that is already running can still be stopped from it.
         */
        fun from(state: CaptureState, keepReady: Boolean = true): CaptureTileState =
            if (!state.isRecording && !keepReady) {
                CaptureTileState(
                    active = false,
                    label = "Record",
                    subtitle = "Turn on in Eudae",
                    action = ForegroundServiceCoordinator.ACTION_START_CAPTURE,
                    available = false,
                )
            } else if (state.isRecording) {
                CaptureTileState(
                    active = true,
                    label = "Recording",
                    subtitle = "Tap to stop",
                    action = ForegroundServiceCoordinator.ACTION_STOP_CAPTURE,
                )
            } else {
                CaptureTileState(
                    active = false,
                    label = "Record",
                    subtitle = "Tap to record",
                    action = ForegroundServiceCoordinator.ACTION_START_CAPTURE,
                )
            }
    }
}
