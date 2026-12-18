// iOS only: the rules ModelTransferEngine takes from Android's DownloadManager (DownloadThread's HTTP
// handling, retries, the metered-network rule), which Android gets from the system and does not test.
import Foundation
import XCTest

@testable import EudaeCore

final class ModelTransferPolicyTests: XCTestCase {
  // ---- The network rule (NWPath.isExpensive as Android's metered network) ----

  func testAWifiOnlyTransferWaitsForWifiOnAnExpensiveNetwork() {
    XCTAssertEqual(
      DownloadCodes.pausedQueuedForWifi,
      ModelTransferNetworkRule.blockedReason(wifiOnly: true, path: ModelNetworkPath(isSatisfied: true, isExpensive: true)))
  }

  func testATransferAllowedOnMobileDataRunsOnAnExpensiveNetwork() {
    XCTAssertNil(
      ModelTransferNetworkRule.blockedReason(wifiOnly: false, path: ModelNetworkPath(isSatisfied: true, isExpensive: true)))
  }

  func testEveryTransferRunsOnAnInexpensiveNetwork() {
    for wifiOnly in [true, false] {
      XCTAssertNil(
        ModelTransferNetworkRule.blockedReason(
          wifiOnly: wifiOnly, path: ModelNetworkPath(isSatisfied: true, isExpensive: false)))
    }
  }

  func testWithoutANetworkEveryTransferWaitsForOne() {
    for wifiOnly in [true, false] {
      for expensive in [true, false] {
        XCTAssertEqual(
          DownloadCodes.pausedWaitingForNetwork,
          ModelTransferNetworkRule.blockedReason(
            wifiOnly: wifiOnly, path: ModelNetworkPath(isSatisfied: false, isExpensive: expensive)))
      }
    }
  }

  // ---- HTTP answers ----

  func testAFreshTransferTakesA200AndRefusesA206() {
    XCTAssertEqual(.body(partial: false), ModelTransferPolicy.classify(statusCode: 200, resuming: false))
    XCTAssertEqual(.stop(.cannotResume), ModelTransferPolicy.classify(statusCode: 206, resuming: false))
  }

  func testAResumedTransferTakesA206AndGivesUpOnAServerThatIgnoresRange() {
    XCTAssertEqual(.body(partial: true), ModelTransferPolicy.classify(statusCode: 206, resuming: true))
    XCTAssertEqual(.stop(.cannotResume), ModelTransferPolicy.classify(statusCode: 200, resuming: true))
  }

  func testRedirectsAndTheirLimits() {
    for code in [301, 302, 303, 307] {
      XCTAssertEqual(.redirect, ModelTransferPolicy.classify(statusCode: code, resuming: false), "code \(code)")
    }
    // DownloadThread does not know 308: an unhandled redirect.
    XCTAssertEqual(.stop(.unhandledHttpCode), ModelTransferPolicy.classify(statusCode: 308, resuming: false))
    XCTAssertEqual(.stop(.unhandledHttpCode), ModelTransferPolicy.classify(statusCode: 304, resuming: false))
    XCTAssertEqual(.stop(.unhandledHttpCode), ModelTransferPolicy.classify(statusCode: 204, resuming: false))
    XCTAssertEqual(5, ModelTransferPolicy.maxRequestsPerAttempt)
  }

  func testAFailedPreconditionOrRangeCannotResume() {
    XCTAssertEqual(.stop(.cannotResume), ModelTransferPolicy.classify(statusCode: 412, resuming: true))
    XCTAssertEqual(.stop(.cannotResume), ModelTransferPolicy.classify(statusCode: 416, resuming: true))
  }

  func testOtherErrorsAreTheirOwnCodeAndOnly500And503AndABrokenConnectionAreRetried() {
    for code in [400, 403, 404, 429, 487, 495, 501, 502, 504, 599] {
      XCTAssertEqual(.stop(.http(code)), ModelTransferPolicy.classify(statusCode: code, resuming: false), "code \(code)")
      XCTAssertEqual(code, ModelTransferStop.http(code).reason)
      XCTAssertFalse(ModelTransferStop.http(code).isRetryable, "code \(code)")
    }
    XCTAssertTrue(ModelTransferStop.http(500).isRetryable)
    XCTAssertTrue(ModelTransferStop.http(503).isRetryable)
    XCTAssertTrue(ModelTransferStop.httpDataError.isRetryable)
    for stop in [ModelTransferStop.cannotResume, .tooManyRedirects, .unhandledHttpCode, .insufficientSpace, .fileError] {
      XCTAssertFalse(stop.isRetryable, "\(stop)")
    }
  }

  func testEveryStopCarriesTheReasonDartAndTheCoordinatorKnow() {
    XCTAssertEqual(DownloadCodes.errorCannotResume, ModelTransferStop.cannotResume.reason)
    XCTAssertEqual(DownloadCodes.errorTooManyRedirects, ModelTransferStop.tooManyRedirects.reason)
    XCTAssertEqual(DownloadCodes.errorUnhandledHttpCode, ModelTransferStop.unhandledHttpCode.reason)
    XCTAssertEqual(DownloadCodes.errorHttpDataError, ModelTransferStop.httpDataError.reason)
    XCTAssertEqual(DownloadCodes.errorInsufficientSpace, ModelTransferStop.insufficientSpace.reason)
    XCTAssertEqual(DownloadCodes.errorFileError, ModelTransferStop.fileError.reason)
  }

  func testRedirectTargets() {
    let current = URL(string: "https://huggingface.co/org/repo/resolve/abc/model.gguf")!

    XCTAssertEqual(
      .success(URL(string: "https://cdn.example/x?sig=1")!),
      ModelTransferPolicy.redirectTarget(location: "https://cdn.example/x?sig=1", from: current))
    XCTAssertEqual(
      .success(URL(string: "https://huggingface.co/other/file")!),
      ModelTransferPolicy.redirectTarget(location: "/other/file", from: current))
    // Android refuses cleartext traffic (HTTP 400); a missing Location is a broken answer.
    XCTAssertEqual(.failure(.http(400)), ModelTransferPolicy.redirectTarget(location: "http://cdn.example/x", from: current))
    XCTAssertEqual(.failure(.httpDataError), ModelTransferPolicy.redirectTarget(location: nil, from: current))
    XCTAssertEqual(.failure(.httpDataError), ModelTransferPolicy.redirectTarget(location: "ftp://cdn.example/x", from: current))
  }

  // ---- Requests and retries ----

  func testAFreshRequestAsksForTheWholeFileUncompressed() {
    XCTAssertEqual(["Accept-Encoding": "identity"], ModelTransferPolicy.requestHeaders(offset: 0, etag: "\"e\""))
  }

  func testAResumedRequestAsksForTheRestOfTheSameFile() {
    XCTAssertEqual(
      ["Accept-Encoding": "identity", "Range": "bytes=1234-", "If-Match": "\"e\""],
      ModelTransferPolicy.requestHeaders(offset: 1234, etag: "\"e\""))
    XCTAssertEqual(
      ["Accept-Encoding": "identity", "Range": "bytes=1234-"], ModelTransferPolicy.requestHeaders(offset: 1234, etag: nil))
  }

  func testTheRetryDelayDoublesFrom30SecondsWithItsSpread() {
    XCTAssertEqual(30_000, ModelTransferPolicy.retryDelayMs(numFailed: 1, retryAfterSeconds: nil, fuzz: 0))
    XCTAssertEqual(60_000, ModelTransferPolicy.retryDelayMs(numFailed: 2, retryAfterSeconds: nil, fuzz: 0))
    XCTAssertEqual(240_000, ModelTransferPolicy.retryDelayMs(numFailed: 4, retryAfterSeconds: nil, fuzz: 0))
    XCTAssertEqual(59_970, ModelTransferPolicy.retryDelayMs(numFailed: 1, retryAfterSeconds: nil, fuzz: 999))
    XCTAssertEqual(45_000, ModelTransferPolicy.retryDelayMs(numFailed: 1, retryAfterSeconds: 45, fuzz: 999))
  }

  func testRetryAfterIsClampedAndSpread() {
    XCTAssertEqual(30, ModelTransferPolicy.retryAfterSeconds(header: "0", spread: 0))
    XCTAssertEqual(130, ModelTransferPolicy.retryAfterSeconds(header: "120", spread: 10))
    XCTAssertEqual(86_400, ModelTransferPolicy.retryAfterSeconds(header: "999999", spread: 0))
    XCTAssertNil(ModelTransferPolicy.retryAfterSeconds(header: nil, spread: 5))
    XCTAssertNil(ModelTransferPolicy.retryAfterSeconds(header: "Wed, 21 Oct 2026 07:28:00 GMT", spread: 5))
    XCTAssertNil(ModelTransferPolicy.retryAfterSeconds(header: "-3", spread: 5))
  }
}
