package org.hashilabs.eudaemonia

/**
 * Pure Kotlin tracker for whether the capture foreground service is running, plus the
 * service's intent actions. Decoupled from Android Framework classes for testability.
 */
class ForegroundServiceCoordinator(
    private val onStartForeground: () -> Unit = {},
    private val onStopForeground: () -> Unit = {}
) {
    companion object {
        const val ACTION_START = "org.hashilabs.eudaemonia.START_FOREGROUND"
        const val ACTION_STOP = "org.hashilabs.eudaemonia.STOP_FOREGROUND"
        const val ACTION_START_CAPTURE = "org.hashilabs.eudaemonia.ACTION_START_CAPTURE"
        const val ACTION_STOP_CAPTURE = "org.hashilabs.eudaemonia.ACTION_STOP_CAPTURE"
    }

    var isRunning: Boolean = false
        private set

    /** Only [ACTION_START] and [ACTION_STOP] change the running state; other actions are ignored. */
    fun handleCommand(action: String?) {
        when (action) {
            ACTION_START -> {
                if (!isRunning) {
                    isRunning = true
                    onStartForeground()
                }
            }
            ACTION_STOP -> {
                if (isRunning) {
                    isRunning = false
                    onStopForeground()
                }
            }
        }
    }
}
