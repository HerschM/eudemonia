import Foundation

/// What the plugin channels and, later, the widget and intent extension need from the capture core.
public protocol CaptureControl: AnyObject {
  var state: CaptureState { get }

  /// Starts a capture off the main thread; `onResult` gets the resulting state on the main queue.
  func start(onResult: @escaping (CaptureState) -> Void)

  /// Stops a capture off the main thread; `onResult` gets the resulting state on the main queue.
  func stop(onResult: @escaping (CaptureState) -> Void)

  /// Lists the committed captures off the main thread; `onResult` runs on the main queue.
  func listCommitted(onResult: @escaping ([CommittedCapture]) -> Void)

  func addListener(_ listener: CaptureListener)
  func removeListener(_ listener: CaptureListener)
}

extension CaptureControl {
  public func start() { start(onResult: { _ in }) }
  public func stop() { stop(onResult: { _ in }) }
}

/// Process-wide owner of the native capture session: the single source of truth for whether
/// a thought is being recorded. Every trigger goes through it and every surface listens to it.
/// It needs no Flutter engine: a recording stopped while no channel is attached is still committed
/// to the inbox, and Dart finds it there later.
///
/// All session work runs on one serial queue, in submission order. Stale part files from a
/// killed process are salvaged first, before any new capture can start. The recording length
/// limit is timed on the same queue, so it queues behind a stop. The same design as `CaptureCore.kt`.
public final class CaptureCore: CaptureControl {
  private let session: CaptureSession
  private let inbox: CaptureInbox
  private let worker: DispatchQueue
  private let mainPoster: (@escaping () -> Void) -> Void

  init(
    session: CaptureSession,
    inbox: CaptureInbox,
    worker: DispatchQueue,
    mainPoster: @escaping (@escaping () -> Void) -> Void
  ) {
    self.session = session
    self.inbox = inbox
    self.worker = worker
    self.mainPoster = mainPoster
  }

  /// Builds the core around the platform's recorder, haptics and audio focus, and queues the salvage
  /// of stale parts as the first task, ahead of any start.
  public static func make(
    inbox: CaptureInbox,
    audio: CaptureRecording,
    haptics: CaptureHaptics,
    audioFocus: CaptureAudioFocus,
    clock: @escaping () -> Int64 = { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) },
    worker: DispatchQueue = DispatchQueue(label: "org.hashilabs.eudaemonia.capture-core", qos: .userInitiated)
  ) -> CaptureCore {
    let mainPoster: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
    let session = CaptureSession(
      audio: audio,
      haptics: haptics,
      inbox: inbox,
      clock: clock,
      mainPoster: mainPoster,
      limitTimer: DispatchCaptureLimitTimer(queue: worker),
      audioFocus: audioFocus
    )
    let core = CaptureCore(session: session, inbox: inbox, worker: worker, mainPoster: mainPoster)
    worker.async {
      let salvaged = inbox.salvageStaleParts()
      if !salvaged.isEmpty { NSLog("CaptureCore: salvaged \(salvaged.count) interrupted capture(s)") }
    }
    return core
  }

  public var state: CaptureState { session.state }

  public func start(onResult: @escaping (CaptureState) -> Void) {
    worker.async { [session, mainPoster] in
      let result = session.start()
      mainPoster { onResult(result) }
    }
  }

  public func stop(onResult: @escaping (CaptureState) -> Void) {
    worker.async { [session, mainPoster] in
      session.stop()
      let result = session.state
      mainPoster { onResult(result) }
    }
  }

  public func listCommitted(onResult: @escaping ([CommittedCapture]) -> Void) {
    worker.async { [inbox, mainPoster] in
      let committed = inbox.listCommitted()
      mainPoster { onResult(committed) }
    }
  }

  public func addListener(_ listener: CaptureListener) { session.addListener(listener) }

  public func removeListener(_ listener: CaptureListener) { session.removeListener(listener) }
}
