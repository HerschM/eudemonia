import Foundation

/// Records microphone audio into a WAV file. Implementations never throw to the caller.
public protocol CaptureRecording: AnyObject {
  /// Starts recording into `target`; false if the microphone could not be started.
  func start(target: URL) -> Bool

  /// Stops recording, finishes the file and returns the recorded duration in ms.
  func stop() -> Int64
}

/// Haptic confirmation of a capture start or stop, fired natively for every trigger source.
public protocol CaptureHaptics: AnyObject {
  func onCaptureStarted()
  func onCaptureStopped()
}

/// Asks other apps to stop playing sound while a thought is recorded, so their sound is not recorded
/// with the voice, and lets them resume afterwards (Android: audio focus; iOS: the audio session).
public protocol CaptureAudioFocus: AnyObject {
  func acquire()
  func release()
}

/// No audio focus at all (Kotlin `CaptureAudioFocus.NONE`).
public final class NoCaptureAudioFocus: CaptureAudioFocus {
  public init() {}
  public func acquire() {}
  public func release() {}
}

/// The capture state machine: idle <-> recording. The same rules and order as `CaptureSession.kt`.
///
/// `start()` and `stop()` are serialised and block for as long as the recorder needs, so callers
/// run them off the main thread (see `CaptureCore`). Haptics fire on the calling thread the
/// moment a start or stop is confirmed; listener callbacks are delivered through `mainPoster`.
///
/// Every recording arms `limitTimer` for `CaptureLimits.maxRecordingMs`; when it fires, the
/// recording is stopped and saved through the same path as a user stop. A stop cancels it.
public final class CaptureSession {
  private let audio: CaptureRecording
  private let haptics: CaptureHaptics
  private let inbox: CaptureInbox
  private let clock: () -> Int64
  private let mainPoster: (@escaping () -> Void) -> Void
  private let limitTimer: CaptureLimitTimer
  private let audioFocus: CaptureAudioFocus

  /// Serialises start and stop (Kotlin `synchronized(lock)`).
  private let lock = NSLock()
  /// Guards only the published state, so a reader never waits for the recorder (Kotlin `@Volatile`).
  private let stateLock = NSLock()
  private let listenersLock = NSLock()

  private var listeners: [CaptureListener] = []
  private var part: URL?
  private var limitHandle: CaptureLimitTimerHandle?

  /// Counts recordings, so a limit that fires late never stops a later recording.
  private var recordingNumber: Int64 = 0

  private var currentState = CaptureState.idle

  public var state: CaptureState {
    stateLock.lock()
    defer { stateLock.unlock() }
    return currentState
  }

  public init(
    audio: CaptureRecording,
    haptics: CaptureHaptics,
    inbox: CaptureInbox,
    clock: @escaping () -> Int64,
    mainPoster: @escaping (@escaping () -> Void) -> Void,
    limitTimer: CaptureLimitTimer,
    audioFocus: CaptureAudioFocus = NoCaptureAudioFocus()
  ) {
    self.audio = audio
    self.haptics = haptics
    self.inbox = inbox
    self.clock = clock
    self.mainPoster = mainPoster
    self.limitTimer = limitTimer
    self.audioFocus = audioFocus
  }

  public func addListener(_ listener: CaptureListener) {
    listenersLock.lock()
    defer { listenersLock.unlock() }
    if !listeners.contains(where: { $0 === listener }) { listeners.append(listener) }
  }

  public func removeListener(_ listener: CaptureListener) {
    listenersLock.lock()
    defer { listenersLock.unlock() }
    listeners.removeAll { $0 === listener }
  }

  /// Starts recording; a no-op (no haptic) when already recording or when the recorder fails.
  @discardableResult
  public func start() -> CaptureState {
    lock.lock()
    defer { lock.unlock() }
    let current = state
    if current.isRecording { return current }
    let startedAtMs = clock()
    let target = inbox.newPartFile(startedAtMs: startedAtMs)
    // Other apps' playback is asked to pause first, so it is not recorded with the voice.
    audioFocus.acquire()
    if !audio.start(target: target) {
      audioFocus.release()
      inbox.discard(target)
      return current
    }
    part = target
    let recording = CaptureState(isRecording: true, startedAtMs: startedAtMs)
    setState(recording)
    recordingNumber += 1
    let thisRecording = recordingNumber
    limitHandle = limitTimer.schedule(delayMs: CaptureLimits.maxRecordingMs) { [weak self] in
      self?.stopAtLimit(thisRecording)
    }
    haptics.onCaptureStarted()
    publish { $0.onStateChanged(recording) }
    return recording
  }

  /// Stops recording and commits the file. Returns nil when idle, or when the commit failed
  /// (the part file then stays for the next salvage).
  @discardableResult
  public func stop() -> SavedCapture? {
    lock.lock()
    defer { lock.unlock() }
    return stopRecording()
  }

  /// The automatic stop at the length limit; a no-op once `recording` has already ended.
  @discardableResult
  private func stopAtLimit(_ recording: Int64) -> SavedCapture? {
    lock.lock()
    defer { lock.unlock() }
    if recording != recordingNumber { return nil }
    return stopRecording()
  }

  /// Callers hold `lock`.
  private func stopRecording() -> SavedCapture? {
    let current = state
    guard current.isRecording, let target = part, let startedAtMs = current.startedAtMs else { return nil }
    limitHandle?.cancel()
    limitHandle = nil
    let durationMs = audio.stop()
    audioFocus.release()
    let committed = inbox.commit(target)
    part = nil
    setState(.idle)
    haptics.onCaptureStopped()
    let saved = committed.map { SavedCapture(file: $0, startedAtMs: startedAtMs, durationMs: durationMs) }
    if let saved { publish { $0.onCaptureSaved(saved) } }
    publish { $0.onStateChanged(.idle) }
    return saved
  }

  private func setState(_ newState: CaptureState) {
    stateLock.lock()
    currentState = newState
    stateLock.unlock()
  }

  /// Listeners are read when the event is delivered, as the Kotlin copy-on-write list is.
  private func publish(_ event: @escaping (CaptureListener) -> Void) {
    mainPoster { [weak self] in
      guard let self else { return }
      self.listenersLock.lock()
      let snapshot = self.listeners
      self.listenersLock.unlock()
      // Swift listeners cannot throw; one that traps takes the process with it, so listeners stay small.
      for listener in snapshot { event(listener) }
    }
  }
}
