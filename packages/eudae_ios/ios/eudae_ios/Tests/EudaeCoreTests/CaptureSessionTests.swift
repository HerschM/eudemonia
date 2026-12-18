// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/CaptureSessionTest.kt case for case,
// with the same fakes: a recorder that writes like the real one, audio focus and haptics that count,
// and a limit timer that holds its tasks until the test lets the time pass.
import Foundation
import XCTest

@testable import EudaeCore

/// Records like the real recorder (header + PCM); refuses to stop when it never started.
final class FakeCaptureRecording: CaptureRecording {
  var startSucceeds = true
  var startCount = 0
  var stopCount = 0
  var target: URL?
  let durationMs: Int64 = 1234

  func start(target: URL) -> Bool {
    startCount += 1
    writeBytes(target, [UInt8](repeating: 0, count: WavFileWriter.headerBytes))
    if !startSucceeds { return false }
    self.target = target
    return true
  }

  func stop() -> Int64 {
    guard let file = target else {
      preconditionFailure("stop() called on a recorder that is not recording")
    }
    stopCount += 1
    appendBytes(file, [UInt8](repeating: 0, count: 32000))
    target = nil
    return durationMs
  }
}

final class FakeAudioFocus: CaptureAudioFocus {
  var calls: [String] = []
  func acquire() { calls.append("acquire") }
  func release() { calls.append("release") }
}

final class FakeHaptics: CaptureHaptics {
  var starts = 0
  var stops = 0
  func onCaptureStarted() { starts += 1 }
  func onCaptureStopped() { stops += 1 }
}

/// Holds scheduled tasks until the test lets the time pass.
final class FakeLimitTimer: CaptureLimitTimer {
  final class Scheduled {
    let delayMs: Int64
    let task: () -> Void
    var cancelled = false

    init(delayMs: Int64, task: @escaping () -> Void) {
      self.delayMs = delayMs
      self.task = task
    }
  }

  var scheduled: [Scheduled] = []

  func schedule(delayMs: Int64, task: @escaping () -> Void) -> CaptureLimitTimerHandle {
    let entry = Scheduled(delayMs: delayMs, task: task)
    scheduled.append(entry)
    return CaptureLimitTimerHandle { entry.cancelled = true }
  }

  /// Runs every task that has not been cancelled, as if their delay had passed.
  func elapse() {
    for entry in scheduled where !entry.cancelled { entry.task() }
  }
}

enum CaptureEvent: Equatable {
  case state(CaptureState)
  case saved(SavedCapture)
}

final class RecordingListener: CaptureListener {
  var events: [CaptureEvent] = []
  func onStateChanged(_ state: CaptureState) { events.append(.state(state)) }
  func onCaptureSaved(_ capture: SavedCapture) { events.append(.saved(capture)) }
}

final class CaptureSessionTests: XCTestCase {
  private let now: Int64 = 1_700_000_000_000
  private var tmp: TemporaryFolder!
  private var dir: URL!
  private var audio: FakeCaptureRecording!
  private var haptics: FakeHaptics!
  private var focus: FakeAudioFocus!
  private var listener: RecordingListener!
  private var limitTimer: FakeLimitTimer!
  private var session: CaptureSession!
  private var clockMs: Int64 = 0

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
    clockMs = now
    dir = tmp.root.appendingPathComponent("capture_inbox", isDirectory: true)
    audio = FakeCaptureRecording()
    haptics = FakeHaptics()
    focus = FakeAudioFocus()
    listener = RecordingListener()
    limitTimer = FakeLimitTimer()
    session = CaptureSession(
      audio: audio,
      haptics: haptics,
      inbox: CaptureInbox(directory: dir),
      clock: { [unowned self] in self.clockMs },
      mainPoster: { $0() },
      limitTimer: limitTimer,
      audioFocus: focus
    )
    session.addListener(listener)
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  private func part(_ ms: Int64) -> URL { dir.appendingPathComponent("\(ms).wav.part") }
  private func wav(_ ms: Int64) -> URL { dir.appendingPathComponent("\(ms).wav") }

  func testStartsIdle() {
    XCTAssertEqual(CaptureState(isRecording: false, startedAtMs: nil), session.state)
  }

  func testStartRecordsIntoPartFileFiresStartHapticAndNotifies() {
    let state = session.start()

    let recording = CaptureState(isRecording: true, startedAtMs: now)
    XCTAssertEqual(recording, state)
    XCTAssertEqual(recording, session.state)
    XCTAssertEqual(part(now), audio.target)
    XCTAssertEqual(1, haptics.starts)
    XCTAssertEqual([.state(recording)], listener.events)
  }

  func testSecondStartIsNoOpWithoutHaptic() {
    _ = session.start()

    let state = session.start()

    XCTAssertEqual(CaptureState(isRecording: true, startedAtMs: now), state)
    XCTAssertEqual(1, audio.startCount)
    XCTAssertEqual(1, haptics.starts)
    XCTAssertEqual(1, listener.events.count)
  }

  func testFailedRecorderStartStaysIdleWithoutHapticAndDiscardsPartFile() {
    audio.startSucceeds = false

    let state = session.start()

    XCTAssertFalse(state.isRecording)
    XCTAssertFalse(session.state.isRecording)
    XCTAssertEqual(0, haptics.starts)
    XCTAssertFalse(fileExists(part(now)))
    XCTAssertTrue(listener.events.isEmpty)
  }

  func testStopCommitsFiresStopHapticAndEmitsSavedThenIdle() {
    _ = session.start()

    let saved = session.stop()

    let committed = wav(now)
    XCTAssertEqual(SavedCapture(file: committed, startedAtMs: now, durationMs: audio.durationMs), saved)
    XCTAssertTrue(fileExists(committed))
    XCTAssertFalse(fileExists(part(now)))
    XCTAssertEqual(1, haptics.stops)
    let idle = CaptureState(isRecording: false, startedAtMs: nil)
    XCTAssertEqual(idle, session.state)
    XCTAssertEqual(
      [.state(CaptureState(isRecording: true, startedAtMs: now)), .saved(saved!), .state(idle)],
      listener.events
    )
  }

  func testStopWhenIdleIsNoOp() {
    XCTAssertNil(session.stop())

    XCTAssertEqual(0, audio.stopCount)
    XCTAssertEqual(0, haptics.stops)
    XCTAssertTrue(listener.events.isEmpty)
  }

  func testRemovedListenerIsNoLongerNotified() {
    session.removeListener(listener)

    _ = session.start()

    XCTAssertTrue(listener.events.isEmpty)
  }

  func testAudioFocusIsHeldExactlyWhileRecording() {
    _ = session.start()
    XCTAssertEqual(["acquire"], focus.calls)

    _ = session.start()  // already recording: nothing more is requested
    XCTAssertEqual(["acquire"], focus.calls)

    _ = session.stop()
    XCTAssertEqual(["acquire", "release"], focus.calls)

    _ = session.stop()  // idle: nothing to give back
    XCTAssertEqual(["acquire", "release"], focus.calls)
  }

  func testAudioFocusIsGivenBackWhenTheRecorderCannotStart() {
    audio.startSucceeds = false
    _ = session.start()
    XCTAssertEqual(["acquire", "release"], focus.calls)
  }

  func testStartArmsTheLimitTimerForTheMaximumLength() {
    _ = session.start()

    XCTAssertEqual([CaptureLimits.maxRecordingMs], limitTimer.scheduled.map(\.delayMs))
  }

  func testFailedRecorderStartArmsNoLimitTimer() {
    audio.startSucceeds = false

    _ = session.start()

    XCTAssertTrue(limitTimer.scheduled.isEmpty)
  }

  func testReachingTheLimitStopsAndSavesOnceLikeAUserStop() {
    _ = session.start()

    limitTimer.elapse()

    let committed = wav(now)
    let saved = SavedCapture(file: committed, startedAtMs: now, durationMs: audio.durationMs)
    XCTAssertTrue(fileExists(committed))
    XCTAssertFalse(fileExists(part(now)))
    XCTAssertEqual(1, audio.stopCount)
    XCTAssertEqual(1, haptics.stops)
    XCTAssertEqual(["acquire", "release"], focus.calls)
    XCTAssertEqual(CaptureState.idle, session.state)
    XCTAssertEqual(
      [.state(CaptureState(isRecording: true, startedAtMs: now)), .saved(saved), .state(.idle)],
      listener.events
    )

    limitTimer.elapse()
    XCTAssertEqual(1, audio.stopCount)
    XCTAssertEqual(1, CaptureInbox(directory: dir).listCommitted().count)
  }

  func testUserStopBeforeTheLimitCancelsTheTimer() {
    _ = session.start()

    _ = session.stop()

    XCTAssertEqual(1, limitTimer.scheduled.count)
    XCTAssertTrue(limitTimer.scheduled[0].cancelled)
    limitTimer.elapse()
    XCTAssertEqual(1, audio.stopCount)
    XCTAssertEqual(1, haptics.stops)
  }

  func testLimitFiringRightAfterAUserStopSavesOneFile() {
    _ = session.start()

    // The limit task was already running when the user stopped, so cancelling came too late.
    _ = session.stop()
    XCTAssertEqual(1, limitTimer.scheduled.count)
    limitTimer.scheduled[0].task()

    XCTAssertEqual(1, audio.stopCount)
    XCTAssertEqual(1, haptics.stops)
    XCTAssertEqual(1, CaptureInbox(directory: dir).listCommitted().count)
    XCTAssertEqual(CaptureState.idle, session.state)
  }

  func testUserStopRightAfterTheLimitIsANoOp() {
    _ = session.start()
    limitTimer.elapse()

    XCTAssertNil(session.stop())

    XCTAssertEqual(1, audio.stopCount)
    XCTAssertEqual(1, haptics.stops)
    XCTAssertEqual(1, CaptureInbox(directory: dir).listCommitted().count)
  }

  func testStartRightAfterTheLimitRecordsAsUsual() {
    _ = session.start()
    limitTimer.elapse()
    clockMs = now + CaptureLimits.maxRecordingMs

    let state = session.start()

    XCTAssertEqual(CaptureState(isRecording: true, startedAtMs: clockMs), state)
    XCTAssertEqual(part(clockMs), audio.target)
    XCTAssertEqual(2, haptics.starts)
    XCTAssertEqual(2, limitTimer.scheduled.count)
    XCTAssertFalse(limitTimer.scheduled.last!.cancelled)
  }

  func testALateLimitOfAnEarlierRecordingNeverStopsTheNextOne() {
    _ = session.start()
    XCTAssertEqual(1, limitTimer.scheduled.count)
    let firstLimit = limitTimer.scheduled[0]
    _ = session.stop()
    clockMs = now + 10_000
    _ = session.start()

    firstLimit.task()

    XCTAssertTrue(session.state.isRecording)
    XCTAssertEqual(1, audio.stopCount)
  }
}
