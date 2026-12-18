// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/CaptureChannelCodecTest.kt case for case.
// Maps are compared as NSDictionary, which is how the Flutter codec sees them (nil travels as NSNull).
import Foundation
import XCTest

@testable import EudaeCore

final class CaptureChannelCodecTests: XCTestCase {
  private func assertMap(_ expected: [String: Any], _ actual: [String: Any], file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(NSDictionary(dictionary: expected), NSDictionary(dictionary: actual), file: file, line: line)
  }

  func testEncodesIdleAndRecordingState() {
    assertMap(
      ["isRecording": false, "startedAtMs": NSNull(), "maxDurationMs": Int64(300_000)],
      CaptureChannelCodec.encodeState(.idle)
    )
    assertMap(
      ["isRecording": true, "startedAtMs": Int64(1_700_000_000_000), "maxDurationMs": Int64(300_000)],
      CaptureChannelCodec.encodeState(CaptureState(isRecording: true, startedAtMs: 1_700_000_000_000))
    )
  }

  func testEveryStateCarriesTheRecordingLimit() {
    for state in [CaptureState.idle, CaptureState(isRecording: true, startedAtMs: 42)] {
      XCTAssertEqual(CaptureLimits.maxRecordingMs, CaptureChannelCodec.encodeState(state)["maxDurationMs"] as? Int64)
    }
  }

  func testEncodesSavedAndCommittedCapturesAsPathAndStartTime() {
    let file = URL(fileURLWithPath: "/data/inbox/42.wav")
    let expected: [String: Any] = ["path": file.path, "startedAtMs": Int64(42)]

    assertMap(expected, CaptureChannelCodec.encodeSaved(SavedCapture(file: file, startedAtMs: 42, durationMs: 900)))
    assertMap(expected, CaptureChannelCodec.encodeCommitted(CommittedCapture(file: file, startedAtMs: 42)))
  }

  func testMethodNamesMatchTheDartContract() {
    XCTAssertEqual("onStateChanged", CaptureChannelCodec.methodOnStateChanged)
    XCTAssertEqual("onCaptureSaved", CaptureChannelCodec.methodOnCaptureSaved)
  }

  // Not in the Kotlin test: Booleans must reach Dart as bool, not as the number 0 or 1.
  func testRecordingFlagIsABooleanNotANumber() {
    let value = CaptureChannelCodec.encodeState(.idle)["isRecording"]!
    XCTAssertTrue(value is Bool)
    XCTAssertTrue(CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID())
  }
}
