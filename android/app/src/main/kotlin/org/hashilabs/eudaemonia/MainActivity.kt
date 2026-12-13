package org.hashilabs.eudaemonia

import android.app.NotificationManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    companion object {
        const val CHANNEL = "org.hashilabs.eudaemonia/hardware_buttons"
        const val AUDIO_CHANNEL = "org.hashilabs.eudaemonia/audio_playback"
        const val CAPTURE_CHANNEL = "org.hashilabs.eudaemonia/capture"
        var activeMethodChannel: MethodChannel? = null
        var activeAudioChannel: MethodChannel? = null

        private const val CAPTURE_PERMISSIONS_REQUEST_CODE = 4201
    }

    private var notificationPermissionRequested = false
    private val telemetryCollector by lazy { SystemTelemetryCollector(applicationContext) }
    private val telemetryExecutor = java.util.concurrent.Executors.newSingleThreadExecutor()
    private val processingWakeLock by lazy { ProcessingWakeLock.create(applicationContext) }

    private var methodChannel: MethodChannel? = null
    private var audioChannel: MethodChannel? = null
    private var mediaPlayer: android.media.MediaPlayer? = null
    private var currentlyPlayingPath: String? = null

    private val captureCore: CaptureControl by lazy { CaptureCore.get(applicationContext) }
    private var captureChannel: MethodChannel? = null
    private var captureListener: CaptureListener? = null
    private var writtenNoteListener: (() -> Unit)? = null
    private var modelFilesChannel: ModelFilesChannel? = null
    private var synthesisWakeChannel: MethodChannel? = null
    private var synthesisWakeListener: (() -> Unit)? = null

    /** This activity's mark in [AppEnginePresence]; a token, so the registry never holds the activity. */
    private val enginePresenceToken = Any()

    /**
     * How many thoughts had waited for the app when this engine attached: what the notification's line would
     * have said just before (Round 8, answer r8-03). Taken once, before [AppEnginePresence] says an engine
     * is here, and told to Dart as `waitedWithoutApp`.
     */
    private var waitedWithoutApp = 0

    /** A Quick Settings tile request is waiting for Android's answer; see [requestAddRecordTile]. */
    private var tileRequestPending = false
    /** The window lost focus since that request started, so Android showed its dialog. */
    private var tileDialogShown = false

    /** Receives Back at the root under predictive back; see [onCreate]. Null before Android 13. */
    private val rootBackCallback: OnBackInvokedCallback? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) createRootBackCallback() else null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Under predictive back (on by default for this app's target SDK on Android 16+) Flutter
        // registers its back callback only while it has a route to pop. At the root the system
        // would handle Back itself and finish the activity when the task was not started from
        // the launcher (the capture notification and widget open it directly). This callback is
        // registered before FlutterActivity registers its own in super.onCreate; the dispatcher
        // gives Back to the callback registered last, so Flutter's always comes first and this
        // one only receives Back at the root.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            rootBackCallback?.let {
                onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, it)
            }
        }
        super.onCreate(savedInstanceState)
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun createRootBackCallback() = OnBackInvokedCallback { sendTaskToBack() }

    /**
     * Back with no route left to pop. Flutter calls this from `SystemNavigator.pop` (the legacy
     * back key, and predictive back while Flutter holds the callback) and skips its default
     * `finish()` when it returns true.
     */
    override fun popSystemNavigator(): Boolean = sendTaskToBack()

    private fun sendTaskToBack(): Boolean = RootBackNavigation.onRootBack { nonRoot -> moveTaskToBack(nonRoot) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        activeMethodChannel = methodChannel
        
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "ensureCaptureService" -> result.success(ensureCaptureService())
                "setKeepCaptureReady" -> {
                    val on = call.argument<Boolean>("on")
                    if (on == null) {
                        result.error("INVALID_ARGUMENT", "The argument 'on' is required", null)
                    } else {
                        result.success(setKeepCaptureReady(on))
                    }
                }
                "captureReadiness" -> result.success(
                    mapOf(
                        "keepReady" to CaptureReadinessPreference.isOn(applicationContext),
                        "serviceRunning" to EudaemoniaForegroundService.isRunning,
                        "notificationBlock" to captureNotificationBlock().wire
                    )
                )
                "openCaptureNotificationSettings" -> result.success(openCaptureNotificationSettings())
                "isForegroundServiceRunning" -> {
                    result.success(EudaemoniaForegroundService.isRunning)
                }
                "playAudio", "pauseAudio", "stopAudio" -> {
                    handleAudioCall(call, result)
                }
                else -> result.notImplemented()
            }
        }

        audioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL)
        activeAudioChannel = audioChannel
        audioChannel?.setMethodCallHandler { call, result ->
            handleAudioCall(call, result)
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SystemTelemetryCollector.CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == SystemTelemetryCollector.METHOD_GET_SNAPSHOT) {
                    // Reading process memory walks /proc; keep it off the UI thread.
                    telemetryExecutor.execute {
                        val snapshot = try {
                            telemetryCollector.snapshot()
                        } catch (e: Exception) {
                            android.util.Log.w("MainActivity", "Telemetry snapshot failed: ${e.message}")
                            null
                        }
                        runOnUiThread { result.success(snapshot) }
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ProcessingWakeLock.CHANNEL)
            .setMethodCallHandler { call, result -> handleProcessingWakeLockCall(call, result) }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ExternalLinkOpener.CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == ExternalLinkOpener.METHOD_OPEN) {
                    result.success(ExternalLinkOpener.open(this, call.argument<String>(ExternalLinkOpener.ARGUMENT_URL)))
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MailComposer.CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == MailComposer.METHOD_COMPOSE) {
                    result.success(
                        MailComposer.compose(
                            this,
                            call.argument<String>(MailComposer.ARGUMENT_TO),
                            call.argument<String>(MailComposer.ARGUMENT_SUBJECT),
                            call.argument<String>(MailComposer.ARGUMENT_BODY),
                        ),
                    )
                } else {
                    result.notImplemented()
                }
            }

        configureCaptureChannel(flutterEngine)
        configureSynthesisWakeChannel(flutterEngine)

        modelFilesChannel?.dispose()
        modelFilesChannel = ModelFilesChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        // With an engine attached the notification stops saying that thoughts wait for the app. It is posted
        // again by onResume, which follows. An engine already attached (an overlapping activity) is not a
        // new start of the app, and this one keeps the number it took.
        if (!AppEnginePresence.isAttached) waitedWithoutApp = WaitingForApp.waitingCount(applicationContext)
        AppEnginePresence.attach(enginePresenceToken)
    }

    private fun isGranted(permission: String): Boolean =
        checkSelfPermission(permission) == android.content.pm.PackageManager.PERMISSION_GRANTED

    /**
     * Starts the keep-alive service, or asks for the runtime permissions it depends on.
     *
     * A `microphone` foreground service may only enter the foreground once RECORD_AUDIO is
     * granted (Android 14+ throws otherwise, and a service that never reaches the foreground
     * crashes the app). The prompt is shown here, while the activity is visible, because it
     * cannot be shown later from a pocket or lock screen trigger.
     */
    private fun startCaptureServiceOrRequestPermissions(): Boolean {
        val micGranted = isGranted(android.Manifest.permission.RECORD_AUDIO)
        val missing = mutableListOf<String>()
        if (!micGranted) {
            missing.add(android.Manifest.permission.RECORD_AUDIO)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !isGranted(android.Manifest.permission.POST_NOTIFICATIONS) &&
            (!micGranted || !notificationPermissionRequested)
        ) {
            // Without it the lock screen capture notification is silently hidden.
            notificationPermissionRequested = true
            missing.add(android.Manifest.permission.POST_NOTIFICATIONS)
        }
        if (missing.isNotEmpty()) {
            requestPermissions(missing.toTypedArray(), CAPTURE_PERMISSIONS_REQUEST_CODE)
        }
        return micGranted && startCaptureService()
    }

    /**
     * The launch call. With `Keep capture ready in the background` on it is [startCaptureServiceOrRequestPermissions];
     * with it off (user report 2026-12-04) nothing is started, but the microphone permission is still
     * asked for, because the in-app Record button needs it. Answers whether the service was started.
     */
    private fun ensureCaptureService(): Boolean {
        if (CaptureReadinessPreference.isOn(applicationContext)) return startCaptureServiceOrRequestPermissions()
        if (!isGranted(android.Manifest.permission.RECORD_AUDIO)) {
            requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO), CAPTURE_PERMISSIONS_REQUEST_CODE)
        }
        return false
    }

    /** Stores the choice and applies it: on starts the service (and asks for permissions), off stops it. */
    private fun setKeepCaptureReady(on: Boolean): Boolean {
        CaptureReadinessPreference.set(applicationContext, on)
        // The tile is greyed out while the choice is off (it cannot record then).
        CaptureTileService.requestRefresh(applicationContext)
        if (on) return startCaptureServiceOrRequestPermissions()
        try {
            startService(Intent(this, EudaemoniaForegroundService::class.java).apply {
                action = ForegroundServiceCoordinator.ACTION_STOP
            })
            // A plain notification posted while the service was not running is not the service's to remove.
            getSystemService(NotificationManager::class.java)?.cancel(EudaemoniaForegroundService.NOTIFICATION_ID)
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Unable to stop the capture service: ${e.message}")
        }
        return true
    }

    /** Why Android may hide the Record notification; see [CaptureNotificationBlock]. */
    private fun captureNotificationBlock(): CaptureNotificationBlock = try {
        val importance = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java)
                ?.getNotificationChannel(EudaemoniaForegroundService.CHANNEL_ID)?.importance
        } else {
            null
        }
        CaptureNotificationBlock.from(NotificationManagerCompat.from(this).areNotificationsEnabled(), importance)
    } catch (e: Exception) {
        android.util.Log.w("MainActivity", "Unable to read the notification block: ${e.message}")
        CaptureNotificationBlock.NONE
    }

    /**
     * Opens Android's page for the Record notification: its own channel when only that is off, the
     * app's notification page otherwise, the app's details before Android 8. Started from the user's tap
     * on the visible activity; answers false when no screen took it.
     */
    private fun openCaptureNotificationSettings(): Boolean {
        val intent = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", packageName, null))
        } else if (captureNotificationBlock() == CaptureNotificationBlock.CHANNEL) {
            Intent(android.provider.Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                .putExtra(android.provider.Settings.EXTRA_CHANNEL_ID, EudaemoniaForegroundService.CHANNEL_ID)
        } else {
            Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
        }
        return try {
            startActivity(intent)
            true
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Unable to open the notification settings: ${e.message}")
            false
        }
    }

    private fun startCaptureService(action: String = ForegroundServiceCoordinator.ACTION_START): Boolean {
        val serviceIntent = Intent(this, EudaemoniaForegroundService::class.java).apply {
            this.action = action
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(serviceIntent)
            } else {
                startService(serviceIntent)
            }
            true
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Unable to start keep-alive service", e)
            false
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CAPTURE_PERMISSIONS_REQUEST_CODE &&
            isGranted(android.Manifest.permission.RECORD_AUDIO)
        ) {
            // With the choice off a plain start would only make the service leave again.
            if (CaptureReadinessPreference.isOn(applicationContext)) startCaptureService()
            // Widgets drawn without the permission open the app; let them record directly now.
            CaptureWidgetUpdater.renderAll(applicationContext, captureCore.state)
        }
    }

    /**
     * `org.hashilabs.eudaemonia/capture`: Dart starts and stops captures and lists the inbox; native
     * pushes every state change and saved file, whatever triggered it, and every note saved in
     * [WriteNoteActivity], while this engine is attached. With no engine nothing is sent and
     * finished files wait in their inboxes. Two calls are about those thoughts that wait for the app
     * (Round 8, answer r8-03): Dart tells how many it will still process itself (`setWaitingForAppCount`,
     * what remains when it is gone) and asks how many had waited when this engine attached
     * (`waitedWithoutApp`, for the hint about the app having been closed).
     */
    private fun configureCaptureChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CAPTURE_CHANNEL)
        captureChannel = channel
        channel.setMethodCallHandler { call, result -> handleCaptureCall(call, result) }

        captureListener?.let { captureCore.removeListener(it) }
        val listener = object : CaptureListener {
            override fun onStateChanged(state: CaptureState) {
                captureChannel?.invokeMethod(
                    CaptureChannelCodec.METHOD_ON_STATE_CHANGED,
                    CaptureChannelCodec.encodeState(state)
                )
            }

            override fun onCaptureSaved(capture: SavedCapture) {
                captureChannel?.invokeMethod(
                    CaptureChannelCodec.METHOD_ON_CAPTURE_SAVED,
                    CaptureChannelCodec.encodeSaved(capture)
                )
            }
        }
        captureCore.addListener(listener)
        captureListener = listener

        // A note saved in WriteNoteActivity while this engine is attached; Dart reads the inbox itself.
        writtenNoteListener?.let { WrittenNoteEvents.removeListener(it) }
        val onWrittenNote: () -> Unit = {
            captureChannel?.invokeMethod(CaptureChannelCodec.METHOD_ON_WRITTEN_NOTE_SAVED, null)
        }
        WrittenNoteEvents.addListener(onWrittenNote)
        writtenNoteListener = onWrittenNote
    }

    /**
     * `org.hashilabs.eudaemonia/synthesis_wake`: Dart asks for the one wake-up of the next synthesis check
     * (`schedule` with `delayMs`, `cancel`); native calls `onWake` when the alarm goes off, while this
     * engine is attached ([SynthesisWakeReceiver] does nothing when no engine is).
     */
    private fun configureSynthesisWakeChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SynthesisWakeAlarm.CHANNEL)
        synthesisWakeChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                SynthesisWakeAlarm.METHOD_SCHEDULE -> {
                    // Dart ints arrive as Integer when they fit in 32 bits, Long otherwise.
                    val delayMs = call.argument<Number>(SynthesisWakeAlarm.ARGUMENT_DELAY_MS)?.toLong()
                    if (delayMs == null) {
                        result.error("INVALID_ARGUMENT", "The argument 'delayMs' is required", null)
                    } else {
                        SynthesisWakeAlarm.schedule(applicationContext, delayMs)
                        result.success(null)
                    }
                }
                SynthesisWakeAlarm.METHOD_CANCEL -> {
                    SynthesisWakeAlarm.cancel(applicationContext)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        synthesisWakeListener?.let { SynthesisWakeEvents.removeListener(it) }
        val onWake: () -> Unit = {
            synthesisWakeChannel?.invokeMethod(SynthesisWakeAlarm.METHOD_ON_WAKE, null)
        }
        SynthesisWakeEvents.addListener(onWake)
        synthesisWakeListener = onWake
    }

    private fun handleCaptureCall(
        call: io.flutter.plugin.common.MethodCall,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        when (call.method) {
            "getState" -> result.success(CaptureChannelCodec.encodeState(captureCore.state))
            "start" -> {
                if (!isGranted(android.Manifest.permission.RECORD_AUDIO)) {
                    startCaptureServiceOrRequestPermissions()
                    result.success(CaptureChannelCodec.encodeState(CaptureState.IDLE))
                    return
                }
                // With the choice off the service exists only for this recording: it is asked to record
                // too (starting is idempotent), so a plain start that finds nothing recording yet
                // cannot make it leave before the recorder is up.
                startCaptureService(
                    if (CaptureReadinessPreference.isOn(applicationContext)) ForegroundServiceCoordinator.ACTION_START
                    else ForegroundServiceCoordinator.ACTION_START_CAPTURE
                )
                captureCore.start { state -> result.success(CaptureChannelCodec.encodeState(state)) }
            }
            // The saved file is not returned here; it always arrives through onCaptureSaved.
            "stop" -> captureCore.stop { state -> result.success(CaptureChannelCodec.encodeState(state)) }
            "listPendingCaptures" -> captureCore.listCommitted { committed ->
                result.success(committed.map(CaptureChannelCodec::encodeCommitted))
            }
            CaptureChannelCodec.METHOD_SET_WAITING_FOR_APP_COUNT -> {
                WaitingForAppCount.set(applicationContext, CaptureChannelCodec.decodeWaitingCount(call.arguments))
                result.success(null)
            }
            CaptureChannelCodec.METHOD_WAITED_WITHOUT_APP -> result.success(waitedWithoutApp)
            "requestPinWidget" -> result.success(
                requestPinCaptureWidget(CaptureWidgetRenderState.Kind.fromWire(call.argument<String>("kind")))
            )
            "requestAddTile" -> requestAddRecordTile(result)
            else -> result.notImplemented()
        }
    }

    /**
     * Offers to add our "Record" tile to Quick Settings (Android 13+) and answers
     * [result] with the [TileAddOutcome.wire] of what the system said, exactly once.
     *
     * User report 2026-12-04: after a few refusals Android answers every request with "not added" at
     * once, without a dialog and before it checks whether the tile is there. So a tile the app knows
     * is added ([QuickTilePresence]) is answered here without asking, and a refusal is told apart
     * by whether the dialog took the window focus ([dialogShown]) before the answer.
     */
    private fun requestAddRecordTile(result: MethodChannel.Result) {
        val answered = java.util.concurrent.atomic.AtomicBoolean(false)
        fun answer(outcome: TileAddOutcome) {
            if (outcome == TileAddOutcome.ADDED || outcome == TileAddOutcome.ALREADY_ADDED) {
                QuickTilePresence.markAdded(applicationContext)
            }
            if (answered.compareAndSet(false, true)) result.success(outcome.wire)
        }
        if (QuickTilePresence.isAdded(applicationContext)) {
            answer(TileAddOutcome.ALREADY_ADDED)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            answer(TileAddOutcome.UNAVAILABLE)
            return
        }
        try {
            val statusBar = getSystemService(android.app.StatusBarManager::class.java)
            if (statusBar == null) {
                answer(TileAddOutcome.UNAVAILABLE)
                return
            }
            tileRequestPending = true
            tileDialogShown = false
            statusBar.requestAddTileService(
                ComponentName(this, CaptureTileService::class.java),
                getString(R.string.capture_tile_label),
                android.graphics.drawable.Icon.createWithResource(this, R.drawable.ic_stat_capture),
                mainExecutor
            ) { code ->
                tileRequestPending = false
                val dialogShown = tileDialogShown
                android.util.Log.i(
                    "MainActivity",
                    "Quick Settings tile request for the Record tile answered $code (dialogShown $dialogShown)"
                )
                answer(TileAddOutcome.from(code, dialogShown))
            }
        } catch (e: Exception) {
            tileRequestPending = false
            android.util.Log.w("MainActivity", "Unable to offer the Quick Settings tile: ${e.message}")
            answer(TileAddOutcome.UNAVAILABLE)
        }
    }

    /**
     * A real "add tile" dialog takes the window focus before the user can answer; Android's silent
     * refusal comes back before any focus change. Only watched while a request is pending.
     */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus && tileRequestPending) tileDialogShown = true
    }

    /**
     * Safety net for the capture notification: should it be missing while the capture service runs
     * (swiped away on Android 14+ and not put back by [CaptureNotificationReposter]), opening the
     * app posts it again.
     */
    override fun onResume() {
        super.onResume()
        if (EudaemoniaForegroundService.isRunning) CaptureNotificationReposter.repost(applicationContext)
    }

    private fun requestPinCaptureWidget(kind: CaptureWidgetRenderState.Kind): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val provider = when (kind) {
            CaptureWidgetRenderState.Kind.RECORD -> RecordWidgetProvider::class.java
            CaptureWidgetRenderState.Kind.WRITE -> WriteWidgetProvider::class.java
            CaptureWidgetRenderState.Kind.BOTH -> CaptureWidgetProvider::class.java
        }
        return try {
            val manager = getSystemService(AppWidgetManager::class.java) ?: return false
            manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(ComponentName(this, provider), null, null)
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Unable to request widget pin: ${e.message}")
            false
        }
    }

    private fun handleProcessingWakeLockCall(
        call: io.flutter.plugin.common.MethodCall,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        try {
            when (call.method) {
                ProcessingWakeLock.METHOD_HOLD -> {
                    // Dart ints arrive as Integer when they fit in 32 bits, Long otherwise.
                    val timeoutMs = call.argument<Number>("timeoutMs")?.toLong() ?: 0L
                    processingWakeLock.hold(call.argument<String>("owner") ?: "", timeoutMs)
                    result.success(null)
                }
                ProcessingWakeLock.METHOD_RELEASE -> {
                    processingWakeLock.release(call.argument<String>("owner") ?: "")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: IllegalArgumentException) {
            result.error("INVALID_ARGUMENT", e.message, null)
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "Processing wake lock call failed: ${e.message}")
            result.error("WAKE_LOCK_ERROR", e.message, null)
        }
    }

    private fun handleAudioCall(call: io.flutter.plugin.common.MethodCall, result: io.flutter.plugin.common.MethodChannel.Result) {
        when (call.method) {
            "playAudio" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.error("INVALID_PATH", "Audio path is required", null)
                    return
                }
                val file = java.io.File(path)
                if (!file.exists()) {
                    android.util.Log.e("MainActivity", "Audio file not found at: $path")
                    result.error("FILE_NOT_FOUND", "Audio file does not exist at $path", null)
                    return
                }

                try {
                    if (mediaPlayer != null && currentlyPlayingPath == path) {
                        mediaPlayer?.start()
                        result.success(true)
                        return
                    }

                    mediaPlayer?.release()
                    mediaPlayer = null

                    val player = android.media.MediaPlayer()
                    player.setAudioAttributes(
                        android.media.AudioAttributes.Builder()
                            .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH)
                            .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                            .build()
                    )
                    player.setDataSource(file.absolutePath)
                    player.prepare()

                    player.setOnCompletionListener {
                        currentlyPlayingPath = null
                        activeAudioChannel?.invokeMethod("onAudioPlaybackComplete", null)
                        activeMethodChannel?.invokeMethod("onAudioPlaybackComplete", null)
                    }
                    player.setOnErrorListener { _, what, extra ->
                        android.util.Log.e("MainActivity", "MediaPlayer error: what=$what, extra=$extra")
                        currentlyPlayingPath = null
                        activeAudioChannel?.invokeMethod("onAudioPlaybackComplete", null)
                        activeMethodChannel?.invokeMethod("onAudioPlaybackComplete", null)
                        true
                    }

                    player.start()
                    mediaPlayer = player
                    currentlyPlayingPath = path
                    result.success(true)
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "Error playing audio file $path", e)
                    currentlyPlayingPath = null
                    result.error("PLAYBACK_ERROR", e.message, null)
                }
            }
            "pauseAudio" -> {
                try {
                    if (mediaPlayer?.isPlaying == true) {
                        mediaPlayer?.pause()
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("PAUSE_ERROR", e.message, null)
                }
            }
            "stopAudio" -> {
                try {
                    mediaPlayer?.stop()
                    mediaPlayer?.release()
                    mediaPlayer = null
                    currentlyPlayingPath = null
                    result.success(true)
                } catch (e: Exception) {
                    result.error("STOP_ERROR", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            rootBackCallback?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        }
        super.onDestroy()
        activeMethodChannel = null
        activeAudioChannel = null
        telemetryExecutor.shutdown()
        // Back only sends the task to the background, so this runs when the task is removed
        // (swiped from recents) or the system destroys the activity. The engine dies with it,
        // and its worker isolates with their models, so no processing can still need the CPU.
        try {
            processingWakeLock.releaseAll()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
            mediaPlayer = null
            currentlyPlayingPath = null
        } catch (_: Exception) {}
        captureListener?.let { captureCore.removeListener(it) }
        captureListener = null
        writtenNoteListener?.let { WrittenNoteEvents.removeListener(it) }
        writtenNoteListener = null
        captureChannel?.setMethodCallHandler(null)
        captureChannel = null
        synthesisWakeListener?.let { SynthesisWakeEvents.removeListener(it) }
        synthesisWakeListener = null
        synthesisWakeChannel?.setMethodCallHandler(null)
        synthesisWakeChannel = null
        modelFilesChannel?.dispose()
        modelFilesChannel = null
        // The engine is gone: thoughts that wait for the app are named in the notification again (Round 8,
        // answer r8-03). Last, so the flag is down when the notification is built.
        AppEnginePresence.detach(enginePresenceToken)
        CaptureNotificationReposter.repostIfShown(applicationContext)
    }
}
