package org.hashilabs.eudaemonia

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Microphone foreground service that keeps the process alive and hosts the capture
 * notification. Its start/stop capture actions come from the notification and the
 * home-screen widget and go straight to [CaptureCore]; it never starts an activity.
 */
class EudaemoniaForegroundService : Service() {

    companion object {
        /** Default importance: a silent-class notification is hidden on many lock screens. */
        const val CHANNEL_ID = "eudaemonia_capture"
        const val NOTIFICATION_ID = 1001

        @Volatile
        var isRunning: Boolean = false
            internal set
    }

    internal lateinit var coordinator: ForegroundServiceCoordinator
    internal var capture: CaptureControl? = null
    internal var captureProvider: (Context) -> CaptureControl = { CaptureCore.get(it) }

    /** Enters the foreground showing [CaptureState]; false if the system refused. */
    internal var foregroundStarter: (CaptureState) -> Boolean = { state -> enterForeground(state) }

    /**
     * The user's choice `Keep capture ready in the background` (user report 2026-12-04). While it is
     * off the service exists only for a recording: see [stopWhenIdle].
     */
    internal var keepReady: () -> Boolean = { CaptureReadinessPreference.isOn(applicationContext ?: this) }

    private val notificationFactory by lazy { CaptureNotificationFactory(this) }

    /**
     * A tap on Record is starting a recording. The notification that enters the foreground first is idle,
     * and the recording replaces it at once, so it does not read how many thoughts wait for the app: nothing
     * runs ahead of the recorder (AGENTS.md 4.A, Round 8, answer r8-03).
     */
    private var startingCapture = false

    /** The notification has a lock-screen form; it is posted again each time the lock state flips. */
    private var lockWatcher: PhoneLockWatcher? = null

    private val captureListener = object : CaptureListener {
        override fun onStateChanged(state: CaptureState) {
            if (!stopWhenIdle(state)) updateNotification(state)
        }
    }

    override fun onCreate() {
        super.onCreate()
        coordinator = ForegroundServiceCoordinator(
            onStartForeground = { isRunning = true },
            onStopForeground = { isRunning = false }
        )
        capture = captureProvider(applicationContext ?: this).also { it.addListener(captureListener) }
        lockWatcher = PhoneLockWatcher(applicationContext ?: this) {
            updateNotification(capture?.state ?: CaptureState.IDLE)
        }.also { it.start() }
    }

    private fun phoneLocked(): Boolean = lockWatcher?.locked ?: false

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ForegroundServiceCoordinator.ACTION_START

        if (action == ForegroundServiceCoordinator.ACTION_STOP) {
            // A recording must not outlive the foreground service that keeps it legitimate.
            capture?.stop()
            leaveForeground()
            return START_NOT_STICKY
        }

        // A widget or notification tap may have started this service in a fresh process with
        // startForegroundService(), which must reach the foreground within 5 s or the app
        // crashes. So every path enters the foreground first, and records only if it did.
        val currentState = capture?.state ?: CaptureState.IDLE
        startingCapture = action == ForegroundServiceCoordinator.ACTION_START_CAPTURE
        if (!foregroundStarter(currentState)) {
            // Typically a restart by the system while the app is in the background, where a
            // microphone service may not enter the foreground. Leave the Record button as a
            // plain notification: tapping it starts this service again, which is then allowed.
            CaptureNotificationRestorer.postIdleNotification(applicationContext ?: this)
            coordinator.handleCommand(ForegroundServiceCoordinator.ACTION_STOP)
            try {
                stopSelf()
            } catch (_: Exception) {}
            return START_NOT_STICKY
        }
        coordinator.handleCommand(ForegroundServiceCoordinator.ACTION_START)

        // A tap that changes nothing (for example Stop on a widget left showing a recording by
        // a killed process) emits no state change, so the surfaces are redrawn from the result.
        // With the choice off, the service leaves from there once no recording runs; a start is
        // judged on the state it leads to, not on the one before it.
        when (action) {
            ForegroundServiceCoordinator.ACTION_START_CAPTURE -> capture?.start { refreshSurfaces(it) }
            ForegroundServiceCoordinator.ACTION_STOP_CAPTURE -> capture?.stop { refreshSurfaces(it) }
            else -> refreshSurfaces(currentState)
        }
        return if (isRunning) START_STICKY else START_NOT_STICKY
    }

    private fun refreshSurfaces(state: CaptureState) {
        if (!stopWhenIdle(state)) updateNotification(state)
        CaptureWidgetUpdater.renderAll(applicationContext ?: this, state)
    }

    /** With the choice off and nothing recording, leaves the foreground and stops; true if it did. */
    private fun stopWhenIdle(state: CaptureState): Boolean {
        if (!CaptureServiceRules.stopsWhenIdle(keepReady(), state.isRecording)) return false
        leaveForeground()
        return true
    }

    /** Takes the notification down with the foreground state and stops the service. */
    private fun leaveForeground() {
        coordinator.handleCommand(ForegroundServiceCoordinator.ACTION_STOP)
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {}
        try {
            stopSelf()
        } catch (_: Exception) {}
    }

    private fun enterForeground(state: CaptureState): Boolean =
        try {
            notificationFactory.createChannel()
            val notification = notificationFactory.build(state, phoneLocked(), readWaitingLine = !startingCapture)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (e: Exception) {
            // For example a missing microphone permission on Android 14+.
            android.util.Log.e("EudaemoniaFgService", "Unable to enter foreground: ${e.message}")
            false
        }

    private fun updateNotification(state: CaptureState) {
        if (!isRunning) return
        try {
            getSystemService(NotificationManager::class.java)
                ?.notify(NOTIFICATION_ID, notificationFactory.build(state, phoneLocked()))
        } catch (e: Exception) {
            android.util.Log.w("EudaemoniaFgService", "Unable to update capture notification: ${e.message}")
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        capture?.removeListener(captureListener)
        lockWatcher?.stop()
        lockWatcher = null
        coordinator.handleCommand(ForegroundServiceCoordinator.ACTION_STOP)
        isRunning = false
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
