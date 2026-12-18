// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/ModelDownloadSourceFaultTest.kt case for case.
import XCTest

@testable import EudaeCore

final class ModelDownloadSourceFaultTests: XCTestCase {
  func testTheSourcesFaultsMoveToTheNextAddress() {
    let reasons = [
      DownloadCodes.errorHttpDataError,
      DownloadCodes.errorUnhandledHttpCode,
      DownloadCodes.errorTooManyRedirects,
      DownloadCodes.errorCannotResume,
    ]
    for reason in reasons {
      XCTAssertTrue(ModelDownloadSourceFault.isSourceFault(reason), "reason \(reason)")
    }
  }

  func testEveryHttpStatusFrom400To599IsTheSourcesFault() {
    for status in [400, 401, 403, 404, 416, 429, 487, 500, 502, 503, 599] {
      XCTAssertTrue(ModelDownloadSourceFault.isSourceFault(status), "status \(status)")
    }
  }

  func testTheDevicesFaultsAndTheUsersCancelDoNotMoveOn() {
    let reasons = [
      DownloadCodes.errorInsufficientSpace,
      DownloadCodes.errorDeviceNotFound,
      DownloadCodes.errorFileError,
      DownloadCodes.errorFileAlreadyExists,
      // Android's own endings, a cancel from its download notification among them.
      DownloadCodes.errorUnknown,
    ]
    for reason in reasons {
      XCTAssertFalse(ModelDownloadSourceFault.isSourceFault(reason), "reason \(reason)")
    }
  }

  func testCodesOutsideTheKnownRangesDoNotMoveOn() {
    // 399 and 600 are the edges just outside the HTTP error range; 0 is "no reason".
    for code in [Int(Int32.min), -1, 0, 1, 100, 200, 302, 399, 600, 999, 1003, 1010, Int(Int32.max)] {
      XCTAssertFalse(ModelDownloadSourceFault.isSourceFault(code), "code \(code)")
    }
  }

  func testTheCodesHaveAndroidsValues() {
    XCTAssertEqual(
      [1, 2, 4, 8, 16],
      [
        DownloadCodes.statusPending, DownloadCodes.statusRunning, DownloadCodes.statusPaused,
        DownloadCodes.statusSuccessful, DownloadCodes.statusFailed,
      ])
    XCTAssertEqual(
      [1, 2, 3, 4],
      [
        DownloadCodes.pausedWaitingToRetry, DownloadCodes.pausedWaitingForNetwork, DownloadCodes.pausedQueuedForWifi,
        DownloadCodes.pausedUnknown,
      ])
    XCTAssertEqual(
      [1000, 1001, 1002, 1004, 1005, 1006, 1007, 1008, 1009],
      [
        DownloadCodes.errorUnknown, DownloadCodes.errorFileError, DownloadCodes.errorUnhandledHttpCode,
        DownloadCodes.errorHttpDataError, DownloadCodes.errorTooManyRedirects, DownloadCodes.errorInsufficientSpace,
        DownloadCodes.errorDeviceNotFound, DownloadCodes.errorCannotResume, DownloadCodes.errorFileAlreadyExists,
      ])
  }
}
