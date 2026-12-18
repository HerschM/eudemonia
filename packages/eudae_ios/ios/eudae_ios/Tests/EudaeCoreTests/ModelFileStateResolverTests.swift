// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/ModelFileStateResolverTest.kt case for case.
import Foundation
import XCTest

@testable import EudaeCore

final class ModelFileStateResolverTests: XCTestCase {
  private let path = "parakeet/encoder.int8.onnx"
  private let size: Int64 = 1_000

  private func facts(
    finalLength: Int64? = nil, hasRecord: Bool = false, row: DownloadRow? = nil, verifying: Bool = false,
    failure: String? = nil
  ) -> ModelFileFacts {
    ModelFileFacts(
      relativePath: path, expectedSizeBytes: size, finalLength: finalLength, hasRecord: hasRecord, row: row,
      verifying: verifying, rememberedFailure: failure)
  }

  private func row(_ status: Int, reason: Int = 0, soFar: Int64 = 0, total: Int64? = nil) -> DownloadRow {
    DownloadRow(status: status, reason: reason, bytesSoFar: soFar, totalBytes: total ?? size, localPath: nil)
  }

  func testFinalFileOfExpectedSizeIsReadyWhateverElseIsKnown() {
    let status = ModelFileStateResolver.resolve(
      facts(finalLength: size, hasRecord: true, row: row(DownloadCodes.statusRunning), failure: "checksum")
    )

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateReady, downloadedBytes: size, totalBytes: size, reason: nil),
      status)
  }

  func testFinalFileOfWrongSizeIsNotReady() {
    let status = ModelFileStateResolver.resolve(facts(finalLength: size - 1))

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateAbsent, downloadedBytes: 0, totalBytes: size, reason: nil),
      status)
  }

  func testNothingKnownIsAbsent() {
    let status = ModelFileStateResolver.resolve(facts())

    XCTAssertEqual(ModelFileStateResolver.stateAbsent, status.state)
    XCTAssertEqual(0, status.downloadedBytes)
    XCTAssertEqual(size, status.totalBytes)
    XCTAssertNil(status.reason)
  }

  func testVerifyingWinsOverTheDownloadRow() {
    let status = ModelFileStateResolver.resolve(
      facts(hasRecord: true, row: row(DownloadCodes.statusSuccessful, soFar: size), verifying: true)
    )

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateVerifying, downloadedBytes: size, totalBytes: size, reason: nil),
      status)
  }

  func testSuccessfulRowNotYetPickedUpIsVerifying() {
    let status = ModelFileStateResolver.resolve(facts(hasRecord: true, row: row(DownloadCodes.statusSuccessful, soFar: size)))

    XCTAssertEqual(ModelFileStateResolver.stateVerifying, status.state)
  }

  func testPendingRowIsQueued() {
    let status = ModelFileStateResolver.resolve(facts(hasRecord: true, row: row(DownloadCodes.statusPending, total: -1)))

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateQueued, downloadedBytes: 0, totalBytes: size, reason: nil),
      status)
  }

  func testRunningRowReportsProgress() {
    let status = ModelFileStateResolver.resolve(facts(hasRecord: true, row: row(DownloadCodes.statusRunning, soFar: 400)))

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateRunning, downloadedBytes: 400, totalBytes: size, reason: nil),
      status)
  }

  func testPausedReasonsAreMapped() {
    let cases: [(Int, String)] = [
      (DownloadCodes.pausedQueuedForWifi, "waiting_for_wifi"),
      (DownloadCodes.pausedWaitingForNetwork, "waiting_for_network"),
      (DownloadCodes.pausedWaitingToRetry, "waiting_to_retry"),
      (DownloadCodes.pausedUnknown, "unknown"),
      (77, "unknown"),
    ]
    for (reason, expected) in cases {
      let status = ModelFileStateResolver.resolve(
        facts(hasRecord: true, row: row(DownloadCodes.statusPaused, reason: reason, soFar: 10))
      )
      XCTAssertEqual(ModelFileStateResolver.statePaused, status.state)
      XCTAssertEqual(expected, status.reason, "reason \(reason)")
      XCTAssertEqual(10, status.downloadedBytes)
    }
  }

  func testFailedReasonsAreMapped() {
    let cases: [(Int, String)] = [
      (DownloadCodes.errorInsufficientSpace, "insufficient_space"),
      (DownloadCodes.errorFileError, "file_error"),
      (DownloadCodes.errorDeviceNotFound, "file_error"),
      (DownloadCodes.errorFileAlreadyExists, "file_error"),
      (404, "http_404"),
      (503, "http_503"),
      (DownloadCodes.errorUnhandledHttpCode, "unknown"),
      (DownloadCodes.errorUnknown, "unknown"),
    ]
    for (reason, expected) in cases {
      let status = ModelFileStateResolver.resolve(facts(hasRecord: true, row: row(DownloadCodes.statusFailed, reason: reason)))
      XCTAssertEqual(ModelFileStateResolver.stateFailed, status.state)
      XCTAssertEqual(expected, status.reason, "reason \(reason)")
    }
  }

  func testRecordUnknownToDownloadManagerIsCancelled() {
    let status = ModelFileStateResolver.resolve(facts(hasRecord: true, row: nil))

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateFailed, downloadedBytes: 0, totalBytes: size, reason: "cancelled"),
      status)
  }

  func testRememberedFailureWithoutRecordIsFailed() {
    let status = ModelFileStateResolver.resolve(facts(failure: "checksum"))

    XCTAssertEqual(
      ModelFileStatus(relativePath: path, state: ModelFileStateResolver.stateFailed, downloadedBytes: 0, totalBytes: size, reason: "checksum"),
      status)
  }

  func testStatusEncodesEveryKey() {
    let map = ModelFileStatus(relativePath: path, state: "paused", downloadedBytes: 5, totalBytes: size, reason: "waiting_for_wifi").toMap()

    XCTAssertEqual(
      NSDictionary(dictionary: [
        "relativePath": path,
        "state": "paused",
        "downloadedBytes": Int64(5),
        "totalBytes": size,
        "reason": "waiting_for_wifi",
      ]),
      NSDictionary(dictionary: map)
    )
    // iOS: a missing reason travels as NSNull, which the Flutter codec sends as Dart's null.
    let absent = ModelFileStatus(relativePath: path, state: "absent", downloadedBytes: 0, totalBytes: size, reason: nil).toMap()
    XCTAssertTrue(absent["reason"] is NSNull)
  }
}
