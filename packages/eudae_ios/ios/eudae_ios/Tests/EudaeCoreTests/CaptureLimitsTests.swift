// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/CaptureLimitsTest.kt case for case.
import Foundation
import XCTest

@testable import EudaeCore

final class CaptureLimitsTests: XCTestCase {
  func testRecordingIsLimitedToFiveMinutes() {
    XCTAssertEqual(5 * 60 * 1000, CaptureLimits.maxRecordingMs)
  }

  func testFormatsMinutesAndSecondsLikeAChronometer() {
    XCTAssertEqual("0:00", CaptureLimits.formatMinutesSeconds(0))
    XCTAssertEqual("0:09", CaptureLimits.formatMinutesSeconds(9_999))
    XCTAssertEqual("1:30", CaptureLimits.formatMinutesSeconds(90_000))
    XCTAssertEqual("5:00", CaptureLimits.formatMinutesSeconds(CaptureLimits.maxRecordingMs))
    XCTAssertEqual("12:05", CaptureLimits.formatMinutesSeconds(725_000))
  }

  func testRunningTimerFormatCarriesTheLimit() {
    XCTAssertEqual("Recording %s / 5:00", CaptureLimits.recordingChronometerFormat)
    let formatted = "1:30".withCString { String(format: CaptureLimits.recordingChronometerFormat, $0) }
    XCTAssertEqual("Recording 1:30 / 5:00", formatted)
  }
}
