// The Kotlin CaptureCore has no unit test of its own; these cover what the Swift core promises in its
// place: stale parts salvaged before the first start, results and events on the main queue, a recording
// committed with nobody listening (no Flutter engine), and the limit timer on the session's queue.
import Foundation
import XCTest

@testable import EudaeCore

final class CaptureCoreTests: XCTestCase {
  private var tmp: TemporaryFolder!
  private var dir: URL!
  private var audio: FakeCaptureRecording!
  private var haptics: FakeHaptics!
  private var focus: FakeAudioFocus!
  private var worker: DispatchQueue!
  private let now: Int64 = 1_700_000_000_000

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
    dir = tmp.root.appendingPathComponent("capture_inbox", isDirectory: true)
    audio = FakeCaptureRecording()
    haptics = FakeHaptics()
    focus = FakeAudioFocus()
    worker = DispatchQueue(label: "CaptureCoreTests.worker")
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  private func makeCore() -> CaptureCore {
    CaptureCore.make(
      inbox: CaptureInbox(directory: dir),
      audio: audio,
      haptics: haptics,
      audioFocus: focus,
      clock: { [now] in now },
      worker: worker
    )
  }

  private func start(_ core: CaptureCore) -> CaptureState {
    let done = expectation(description: "start result")
    var result: CaptureState?
    core.start { state in
      XCTAssertTrue(Thread.isMainThread)
      result = state
      done.fulfill()
    }
    wait(for: [done], timeout: 5)
    return result!
  }

  private func stop(_ core: CaptureCore) -> CaptureState {
    let done = expectation(description: "stop result")
    var result: CaptureState?
    core.stop { state in
      XCTAssertTrue(Thread.isMainThread)
      result = state
      done.fulfill()
    }
    wait(for: [done], timeout: 5)
    return result!
  }

  private func listCommitted(_ core: CaptureCore) -> [CommittedCapture] {
    let done = expectation(description: "list result")
    var result: [CommittedCapture] = []
    core.listCommitted { committed in
      XCTAssertTrue(Thread.isMainThread)
      result = committed
      done.fulfill()
    }
    wait(for: [done], timeout: 5)
    return result
  }

  func testStalePartsAreSalvagedBeforeTheFirstStart() {
    let stale = CaptureInbox(directory: dir).newPartFile(startedAtMs: 1000)
    writeBytes(stale, [UInt8](repeating: 0, count: WavFileWriter.headerBytes + CaptureInbox.minSalvageDataBytes + 2))

    let core = makeCore()
    let state = start(core)

    XCTAssertEqual(CaptureState(isRecording: true, startedAtMs: now), state)
    XCTAssertEqual([1000], listCommitted(core).map(\.startedAtMs))
    XCTAssertTrue(fileExists(dir.appendingPathComponent("\(now).wav.part")))
  }

  func testStartAndStopAnswerOnTheMainQueueAndTheListenerHearsTheSavedFile() {
    let core = makeCore()
    let listener = RecordingListener()
    core.addListener(listener)

    XCTAssertEqual(CaptureState(isRecording: true, startedAtMs: now), start(core))
    XCTAssertEqual(CaptureState(isRecording: true, startedAtMs: now), core.state)
    XCTAssertEqual(CaptureState.idle, stop(core))

    // The events were posted to the main queue before the stop result.
    let saved = SavedCapture(file: dir.appendingPathComponent("\(now).wav"), startedAtMs: now, durationMs: audio.durationMs)
    XCTAssertEqual(
      [.state(CaptureState(isRecording: true, startedAtMs: now)), .saved(saved), .state(.idle)],
      listener.events
    )
    XCTAssertEqual(1, haptics.starts)
    XCTAssertEqual(1, haptics.stops)
  }

  func testARecordingIsCommittedWithNobodyListening() {
    let core = makeCore()

    _ = start(core)
    _ = stop(core)

    XCTAssertEqual([CommittedCapture(file: dir.appendingPathComponent("\(now).wav"), startedAtMs: now)], listCommitted(core))
  }

  func testAStopWhileIdleAnswersIdle() {
    let core = makeCore()

    XCTAssertEqual(CaptureState.idle, stop(core))
    XCTAssertEqual(0, audio.stopCount)
  }

  func testDispatchLimitTimerRunsTheTaskOnItsQueueAfterTheDelay() {
    let timer = DispatchCaptureLimitTimer(queue: worker)
    let ran = expectation(description: "task ran")
    let key = DispatchSpecificKey<String>()
    worker.setSpecific(key: key, value: "worker")

    _ = timer.schedule(delayMs: 10) {
      XCTAssertEqual("worker", DispatchQueue.getSpecific(key: key))
      ran.fulfill()
    }

    wait(for: [ran], timeout: 5)
  }

  func testDispatchLimitTimerDoesNotRunACancelledTask() {
    let timer = DispatchCaptureLimitTimer(queue: worker)
    let ran = expectation(description: "task ran")
    ran.isInverted = true

    let handle = timer.schedule(delayMs: 50) { ran.fulfill() }
    handle.cancel()

    wait(for: [ran], timeout: 0.3)
  }
}
