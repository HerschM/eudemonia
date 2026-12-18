// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/ModelDownloadCoordinatorTest.kt case for
// case, with the same fakes (a store, a transport that plays DownloadManager) and the same expected values.
import CryptoKit
import Foundation
import XCTest

@testable import EudaeCore

final class ModelDownloadCoordinatorTests: XCTestCase {
  private final class FakeStore: ModelDownloadRecordStore {
    var records: [String: ModelDownloadRecord] = [:]
    private var order: [String] = []

    func get(_ relativePath: String) -> ModelDownloadRecord? { records[relativePath] }
    func all() -> [ModelDownloadRecord] { order.compactMap { records[$0] } }
    func put(_ record: ModelDownloadRecord) {
      if records[record.relativePath] == nil { order.append(record.relativePath) }
      records[record.relativePath] = record
    }
    func remove(_ relativePath: String) {
      records.removeValue(forKey: relativePath)
      order.removeAll { $0 == relativePath }
    }
  }

  private struct EnqueueFailure: Error {}

  private final class FakeTransport: ModelDownloadTransport {
    var enqueued: [ModelTransferRequest] = []
    var rows: [Int64: DownloadRow] = [:]
    var removed: [Int64] = []
    var enqueueFailure: Error?
    private var nextId: Int64 = 100

    func enqueue(_ request: ModelTransferRequest) throws -> Int64 {
      if let enqueueFailure { throw enqueueFailure }
      enqueued.append(request)
      let id = nextId
      nextId += 1
      rows[id] = DownloadRow(status: DownloadCodes.statusPending, reason: 0, bytesSoFar: 0, totalBytes: -1, localPath: nil)
      return id
    }

    func query(_ downloadId: Int64) -> DownloadRow? { rows[downloadId] }

    func remove(_ downloadId: Int64) {
      removed.append(downloadId)
      rows.removeValue(forKey: downloadId)
    }
  }

  private let content = Data("model weights".utf8)
  private lazy var goodHash = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
  private let path = "parakeet/encoder.int8.onnx"

  private var tmp: TemporaryFolder!
  private var root: URL!
  private var store: FakeStore!
  private var transport: FakeTransport!
  private var freeSpace = Int64.max
  private var hashCalls = 0
  private var pendingVerifications: [() -> Void] = []
  private var runVerificationInline = true
  private var changes = 0
  private var logLines: [String] = []
  private var coordinator: ModelDownloadCoordinator!

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
    root = tmp.root.appendingPathComponent("files", isDirectory: true)
    try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    store = FakeStore()
    transport = FakeTransport()
    let verifier = Sha256Verifier()
    coordinator = ModelDownloadCoordinator(
      rootDir: root,
      store: store,
      transport: transport,
      freeSpaceBytes: { [unowned self] in freeSpace },
      hasher: { [unowned self] file in
        hashCalls += 1
        return try verifier.hexDigest(file)
      },
      runVerification: { [unowned self] task in if runVerificationInline { task() } else { pendingVerifications.append(task) } },
      onChanged: { [unowned self] in changes += 1 },
      log: { [unowned self] in logLines.append($0) }
    )
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  private func request(
    relativePath: String? = nil, sha256: String? = nil, size: Int64? = nil, urls: [String]? = nil,
    title: String = "Speech model", wifiOnly: Bool = true
  ) -> ModelDownloadRequest {
    let rel = relativePath ?? path
    return ModelDownloadRequest(
      relativePath: rel, urls: urls ?? ["https://example.org/\(rel)"], sha256: sha256 ?? goodHash,
      sizeBytes: size ?? Int64(content.count), title: title, wifiOnly: wifiOnly)
  }

  private var first: String { "https://first.example/\(path)" }
  private var second: String { "https://second.example/\(path)" }
  private var third: String { "https://third.example/\(path)" }

  private func twoAddresses() -> ModelDownloadRequest { request(urls: [first, second]) }

  private var partialFile: URL { root.appendingPathComponent("model_downloads/\(path).part") }
  private var finalFile: URL { root.appendingPathComponent(path) }

  private func write(_ url: URL, _ data: Data) {
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! data.write(to: url)
  }

  /// Plays the transport giving up on the current transfer.
  private func failTransfer(_ reason: Int) {
    let record = store.records[path]!
    transport.rows[record.downloadId] = DownloadRow(
      status: DownloadCodes.statusFailed, reason: reason, bytesSoFar: 0, totalBytes: -1, localPath: nil)
  }

  private func stateOf(_ relativePath: String? = nil, size: Int64? = nil) -> ModelFileStatus {
    try! coordinator.status([ModelFileQuery(relativePath: relativePath ?? path, sizeBytes: size ?? Int64(content.count))])
      .first!
  }

  /// Plays the transport finishing the transfer: the bytes land in the partial file.
  private func completeTransfer(_ bytes: Data? = nil) {
    let bytes = bytes ?? content
    let record = store.records[path]!
    write(partialFile, bytes)
    transport.rows[record.downloadId] = DownloadRow(
      status: DownloadCodes.statusSuccessful, reason: 0, bytesSoFar: Int64(bytes.count), totalBytes: Int64(bytes.count),
      localPath: nil)
  }

  private func assertInvalid(_ message: String, _ body: () throws -> Void) {
    XCTAssertThrowsError(try body(), message) { XCTAssertTrue($0 is ModelFilesArgumentError, message) }
  }

  func testDownloadEnqueuesTransferAndPersistsRecord() throws {
    XCTAssertTrue(try coordinator.download(request()))

    XCTAssertEqual(1, transport.enqueued.count)
    let sent = transport.enqueued[0]
    XCTAssertEqual("https://example.org/\(path)", sent.url)
    XCTAssertEqual("model_downloads/\(path).part", sent.destinationSubPath)
    XCTAssertEqual("Speech model", sent.title)
    XCTAssertTrue(sent.wifiOnly)
    XCTAssertEqual(
      ModelDownloadRecord(
        relativePath: path, downloadId: 100, sha256: goodHash, sizeBytes: Int64(content.count),
        urls: ["https://example.org/\(path)"], urlIndex: 0, title: "Speech model", wifiOnly: true),
      store.records[path]
    )
    XCTAssertEqual(ModelFileStateResolver.stateQueued, stateOf().state)
  }

  func testDownloadDeletesStalePartialFileFirst() throws {
    write(partialFile, Data("old".utf8))

    _ = try coordinator.download(request())

    XCTAssertFalse(fileExists(partialFile))
  }

  func testDownloadWhileActiveDoesNotEnqueueAgain() throws {
    _ = try coordinator.download(request())

    XCTAssertTrue(try coordinator.download(request()))

    XCTAssertEqual(1, transport.enqueued.count)
  }

  func testDownloadOfReadyFileDoesNothing() throws {
    write(finalFile, content)

    XCTAssertTrue(try coordinator.download(request()))

    XCTAssertTrue(transport.enqueued.isEmpty)
  }

  func testInsufficientSpaceRefusesAndReportsFailure() throws {
    freeSpace = Int64(content.count) + ModelDownloadCoordinator.spaceHeadroomBytes - 1

    XCTAssertFalse(try coordinator.download(request()))

    XCTAssertTrue(transport.enqueued.isEmpty)
    XCTAssertTrue(store.records.isEmpty)
    let state = stateOf()
    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("insufficient_space", state.reason)
  }

  func testSuccessfulTransferWithGoodHashBecomesReady() throws {
    _ = try coordinator.download(request())
    completeTransfer()

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateReady, state.state)
    XCTAssertEqual(content, fileBytes(finalFile))
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual([100], transport.removed)
    XCTAssertEqual(1, changes)
  }

  func testBadHashDeletesFileAndFailsWithChecksum() throws {
    _ = try coordinator.download(request())
    completeTransfer(Data("tampered bits!".utf8.prefix(content.count)))

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("checksum", state.reason)
    XCTAssertFalse(fileExists(finalFile))
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual(1, changes)
  }

  func testWrongLengthFailsWithChecksumWithoutHashing() throws {
    _ = try coordinator.download(request())
    completeTransfer(content + [1])

    XCTAssertEqual("checksum", stateOf().reason)
    XCTAssertEqual(0, hashCalls)
  }

  func testChecksumFailureIsClearedByNextDownload() throws {
    _ = try coordinator.download(request())
    completeTransfer(Data(count: content.count))
    XCTAssertEqual("checksum", stateOf().reason)

    XCTAssertTrue(try coordinator.download(request()))

    XCTAssertEqual(ModelFileStateResolver.stateQueued, stateOf().state)
  }

  func testUnknownDownloadIdIsCancelled() throws {
    _ = try coordinator.download(request())
    transport.rows.removeAll()

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("cancelled", state.reason)
  }

  func testFailedTransferIsReplacedOnRetry() throws {
    _ = try coordinator.download(request())
    transport.rows[100] = DownloadRow(status: DownloadCodes.statusFailed, reason: 404, bytesSoFar: 0, totalBytes: -1, localPath: nil)
    XCTAssertEqual("http_404", stateOf().reason)

    XCTAssertTrue(try coordinator.download(request()))

    XCTAssertEqual([100], transport.removed)
    XCTAssertEqual(101, store.records[path]!.downloadId)
  }

  func testDoubleReconcileVerifiesOnce() throws {
    runVerificationInline = false
    _ = try coordinator.download(request())
    completeTransfer()

    coordinator.reconcile()
    coordinator.reconcile()
    XCTAssertEqual(ModelFileStateResolver.stateVerifying, stateOf().state)

    XCTAssertEqual(1, pendingVerifications.count)
    pendingVerifications.removeFirst()()
    coordinator.reconcile()

    XCTAssertTrue(pendingVerifications.isEmpty)
    XCTAssertEqual(1, hashCalls)
    XCTAssertEqual(ModelFileStateResolver.stateReady, stateOf().state)
  }

  func testCancelDuringVerificationDiscardsTheResult() throws {
    runVerificationInline = false
    _ = try coordinator.download(request())
    completeTransfer()
    coordinator.reconcile()

    try coordinator.cancel(path)
    pendingVerifications.removeFirst()()

    XCTAssertFalse(fileExists(finalFile))
    XCTAssertEqual(ModelFileStateResolver.stateAbsent, stateOf().state)
  }

  func testCancelRemovesTransferPartialAndRecord() throws {
    _ = try coordinator.download(request())
    write(partialFile, Data("half".utf8))

    try coordinator.cancel(path)

    XCTAssertEqual([100], transport.removed)
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual(ModelFileStateResolver.stateAbsent, stateOf().state)
  }

  func testDeleteRemovesFinalFile() throws {
    write(finalFile, content)
    XCTAssertEqual(ModelFileStateResolver.stateReady, stateOf().state)

    try coordinator.delete(path)

    XCTAssertFalse(fileExists(finalFile))
    XCTAssertEqual(ModelFileStateResolver.stateAbsent, stateOf().state)
  }

  func testStatusKeepsRequestOrder() throws {
    write(root.appendingPathComponent("b.gguf"), content)

    let states = try coordinator.status([
      ModelFileQuery(relativePath: "a.gguf", sizeBytes: Int64(content.count)),
      ModelFileQuery(relativePath: "b.gguf", sizeBytes: Int64(content.count)),
    ])

    XCTAssertEqual(["a.gguf", "b.gguf"], states.map(\.relativePath))
    XCTAssertEqual(["absent", "ready"], states.map(\.state))
  }

  func testPathsEscapingTheFilesDirAreRejected() {
    let bad = [
      "../evil.gguf", "/etc/passwd", "a/../../b", "a/./b", "a//b", "", "a\\b",
      "model_downloads/x.gguf", "parakeet/",
    ]
    for relativePath in bad {
      assertInvalid("download \(relativePath)") { _ = try coordinator.download(request(relativePath: relativePath)) }
      assertInvalid("status \(relativePath)") {
        _ = try coordinator.status([ModelFileQuery(relativePath: relativePath, sizeBytes: 1)])
      }
      assertInvalid("cancel \(relativePath)") { try coordinator.cancel(relativePath) }
      assertInvalid("delete \(relativePath)") { try coordinator.delete(relativePath) }
    }
    XCTAssertTrue(transport.enqueued.isEmpty)
  }

  func testMalformedDownloadArgumentsAreRejected() {
    assertInvalid("short sha256") { _ = try coordinator.download(request(sha256: "abc")) }
    assertInvalid("zero size") { _ = try coordinator.download(request(size: 0)) }
    XCTAssertNil(store.records[path])
  }

  func testRecordEncodingRoundTrips() {
    let record = ModelDownloadRecord(relativePath: path, downloadId: 42, sha256: goodHash, sizeBytes: 1_234_567_890_123)

    XCTAssertEqual(record, ModelDownloadRecord.decode(path, record.encode()))
    XCTAssertNil(ModelDownloadRecord.decode(path, "garbage"))
    XCTAssertNil(ModelDownloadRecord.decode(path, nil))
  }

  // ---- Second download source (Round 8, decision 16) ----

  func testEverySourceFaultMovesToTheNextAddressAndTheFileKeepsDownloading() throws {
    let reasons = [
      DownloadCodes.errorHttpDataError,
      DownloadCodes.errorUnhandledHttpCode,
      DownloadCodes.errorTooManyRedirects,
      DownloadCodes.errorCannotResume,
      400, 404, 416, 500, 503,
    ]
    for reason in reasons {
      _ = try coordinator.download(twoAddresses())
      failTransfer(reason)

      let state = stateOf()

      XCTAssertEqual(ModelFileStateResolver.stateQueued, state.state, "reason \(reason)")
      XCTAssertNil(state.reason, "reason \(reason)")
      XCTAssertEqual(second, transport.enqueued.last?.url, "reason \(reason)")
      XCTAssertEqual(1, store.records[path]?.urlIndex, "reason \(reason)")

      try coordinator.cancel(path)
      transport.enqueued.removeAll()
    }
  }

  func testTheNextAddressKeepsTheDestinationTheTitleAndTheNetworkChoice() throws {
    _ = try coordinator.download(request(urls: [first, second], title: "Language model", wifiOnly: false))
    failTransfer(503)
    _ = stateOf()

    let sent = transport.enqueued.last!

    XCTAssertEqual(second, sent.url)
    XCTAssertEqual("model_downloads/\(path).part", sent.destinationSubPath)
    XCTAssertEqual("Language model", sent.title)
    XCTAssertFalse(sent.wifiOnly)
  }

  func testMovingOnRemovesTheFailedTransferAndItsPartialFile() throws {
    _ = try coordinator.download(twoAddresses())
    write(partialFile, Data("half".utf8))
    failTransfer(503)

    _ = stateOf()

    XCTAssertEqual([100], transport.removed)
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertEqual(101, store.records[path]!.downloadId)
    XCTAssertEqual(2, transport.enqueued.count)
  }

  func testReconcileAloneMovesToTheNextAddress() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(502)

    coordinator.reconcile()

    XCTAssertEqual(second, transport.enqueued.last?.url)
    XCTAssertEqual(1, store.records[path]!.urlIndex)
  }

  func testAFailureThatIsNotTheSourcesFaultIsReportedAsBeforeWithoutMovingOn() throws {
    let cases: [(Int, String)] = [
      (DownloadCodes.errorInsufficientSpace, "insufficient_space"),
      (DownloadCodes.errorDeviceNotFound, "file_error"),
      (DownloadCodes.errorFileError, "file_error"),
      (DownloadCodes.errorFileAlreadyExists, "file_error"),
      // Android's own endings (a cancel from its download notification among them).
      (DownloadCodes.errorUnknown, "unknown"),
    ]
    for (reason, expected) in cases {
      _ = try coordinator.download(twoAddresses())
      failTransfer(reason)

      let state = stateOf()

      XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state, "reason \(reason)")
      XCTAssertEqual(expected, state.reason, "reason \(reason)")
      XCTAssertEqual(1, transport.enqueued.count, "reason \(reason)")
      XCTAssertEqual(0, store.records[path]?.urlIndex, "reason \(reason)")
      XCTAssertTrue(transport.removed.isEmpty, "reason \(reason)")

      try coordinator.cancel(path)
      transport.enqueued.removeAll()
      transport.removed.removeAll()
    }
  }

  func testTheLastAddressFailingIsReportedAsAFailureIs() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(404)
    _ = stateOf()
    failTransfer(503)

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("http_503", state.reason)
    XCTAssertEqual(2, transport.enqueued.count)
    XCTAssertEqual(1, store.records[path]!.urlIndex)
  }

  func testADataErrorAtTheLastAddressIsReportedAsUnknownAsBefore() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(DownloadCodes.errorHttpDataError)
    _ = stateOf()
    failTransfer(DownloadCodes.errorHttpDataError)

    XCTAssertEqual("unknown", stateOf().reason)
    XCTAssertEqual(2, transport.enqueued.count)
  }

  func testAListOfOneAddressBehavesAsBefore() throws {
    _ = try coordinator.download(request())
    failTransfer(503)

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("http_503", state.reason)
    XCTAssertEqual(1, transport.enqueued.count)
    XCTAssertTrue(transport.removed.isEmpty)
    XCTAssertTrue(logLines.isEmpty)
  }

  func testAWrongCopyAtAnAddressMovesOnAndAfterTheLastAddressIsReportedAsAChecksumFailure() throws {
    _ = try coordinator.download(twoAddresses())
    completeTransfer(Data(count: content.count))

    let moved = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateQueued, moved.state)
    XCTAssertEqual(second, transport.enqueued.last?.url)
    XCTAssertEqual(1, store.records[path]!.urlIndex)
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertFalse(fileExists(finalFile))
    XCTAssertEqual([100], Array(transport.removed.prefix(1)))

    completeTransfer(Data(count: content.count))

    let failed = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, failed.state)
    XCTAssertEqual("checksum", failed.reason)
    XCTAssertFalse(fileExists(finalFile))
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual(2, transport.enqueued.count)
  }

  func testAWrongSizeAtAnAddressMovesOnWithoutHashing() throws {
    _ = try coordinator.download(twoAddresses())
    completeTransfer(content + [1])

    XCTAssertEqual(ModelFileStateResolver.stateQueued, stateOf().state)
    XCTAssertEqual(second, transport.enqueued.last?.url)

    completeTransfer(content + [1])

    XCTAssertEqual("checksum", stateOf().reason)
    XCTAssertEqual(0, hashCalls)
  }

  func testAFileErrorWhileVerifyingDoesNotMoveOn() throws {
    _ = try coordinator.download(twoAddresses())
    completeTransfer()
    try FileManager.default.removeItem(at: partialFile)

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("file_error", state.reason)
    XCTAssertEqual(1, transport.enqueued.count)
  }

  func testSuccessOnTheSecondAddressEndsAsANormalSuccess() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(404)
    _ = stateOf()
    completeTransfer()

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateReady, state.state)
    XCTAssertEqual(content, fileBytes(finalFile))
    XCTAssertFalse(fileExists(partialFile))
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual([100, 101], transport.removed)
    XCTAssertEqual(1, changes)
  }

  func testThreeAddressesAreTriedInOrderUntilOneServesAGoodCopy() throws {
    _ = try coordinator.download(request(urls: [first, second, third]))
    failTransfer(404)
    XCTAssertEqual(ModelFileStateResolver.stateQueued, stateOf().state)
    completeTransfer(Data(count: content.count))
    XCTAssertEqual(ModelFileStateResolver.stateQueued, stateOf().state)
    XCTAssertEqual(2, store.records[path]!.urlIndex)
    completeTransfer()

    XCTAssertEqual(ModelFileStateResolver.stateReady, stateOf().state)
    XCTAssertEqual([first, second, third], transport.enqueued.map(\.url))
    XCTAssertTrue(store.records.isEmpty)
  }

  func testTheUsersCancelDuringTheSecondAddressCancelsTheWholeDownload() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(503)
    _ = stateOf()

    try coordinator.cancel(path)

    XCTAssertEqual([100, 101], transport.removed)
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual(ModelFileStateResolver.stateAbsent, stateOf().state)
    coordinator.reconcile()
    XCTAssertEqual(2, transport.enqueued.count)
  }

  func testATransferThatVanishedDuringTheSecondAddressIsCancelledNotRetried() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(503)
    _ = stateOf()
    transport.rows.removeValue(forKey: 101)

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("cancelled", state.reason)
    XCTAssertEqual(2, transport.enqueued.count)
  }

  func testADownloadWhileTheSecondAddressIsRunningDoesNotRestart() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(503)
    _ = stateOf()

    XCTAssertTrue(try coordinator.download(twoAddresses()))

    XCTAssertEqual(2, transport.enqueued.count)
    XCTAssertEqual(1, store.records[path]!.urlIndex)
  }

  func testANewDownloadAfterAFailureStartsAgainFromTheFirstAddress() throws {
    _ = try coordinator.download(twoAddresses())
    failTransfer(404)
    _ = stateOf()
    failTransfer(500)
    XCTAssertEqual("http_500", stateOf().reason)

    XCTAssertTrue(try coordinator.download(twoAddresses()))

    XCTAssertEqual(first, transport.enqueued.last?.url)
    XCTAssertEqual(3, transport.enqueued.count)
    let record = store.records[path]!
    XCTAssertEqual(0, record.urlIndex)
    XCTAssertEqual(102, record.downloadId)
    XCTAssertEqual([100, 101], transport.removed)
    XCTAssertEqual(ModelFileStateResolver.stateQueued, stateOf().state)
  }

  func testANewDownloadAfterAChecksumFailureStartsAgainFromTheFirstAddress() throws {
    _ = try coordinator.download(twoAddresses())
    completeTransfer(Data(count: content.count))
    _ = stateOf()
    completeTransfer(Data(count: content.count))
    XCTAssertEqual("checksum", stateOf().reason)

    XCTAssertTrue(try coordinator.download(twoAddresses()))

    XCTAssertEqual(first, transport.enqueued.last?.url)
    XCTAssertEqual(0, store.records[path]!.urlIndex)
  }

  func testAnAddressThatCannotBeStartedLeavesTheFailureAsItWas() throws {
    _ = try coordinator.download(twoAddresses())
    transport.enqueueFailure = EnqueueFailure()
    failTransfer(503)

    let state = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, state.state)
    XCTAssertEqual("http_503", state.reason)
    XCTAssertTrue(store.records.isEmpty)
    XCTAssertEqual(1, transport.enqueued.count)
  }

  func testTheSwitchIsLoggedOnceWithoutTheAddress() throws {
    _ = try coordinator.download(
      request(urls: ["https://a.example/f?token=SECRET1", "https://b.example/f?token=SECRET2"])
    )
    failTransfer(503)

    _ = stateOf()
    _ = stateOf()

    XCTAssertEqual(1, logLines.count)
    let line = logLines[0]
    XCTAssertTrue(line.contains(path), line)
    XCTAssertTrue(line.contains("index 1"), line)
    XCTAssertTrue(line.contains("503"), line)
    for secret in ["https", "example", "token", "SECRET"] {
      XCTAssertFalse(line.contains(secret), "\(secret) in: \(line)")
    }
  }

  func testAddressListsThatAreEmptyOrHaveABlankEntryAreRejected() {
    assertInvalid("empty list") { _ = try coordinator.download(request(urls: [])) }
    assertInvalid("blank entry") { _ = try coordinator.download(request(urls: [first, " "])) }
    XCTAssertTrue(transport.enqueued.isEmpty)
    XCTAssertTrue(store.records.isEmpty)
  }

  func testARecordWrittenByTheReleasedAppStillDecodesAsASingleAddressDownload() {
    let old = ModelDownloadRecord.decode(path, "100|\(goodHash)|\(content.count)")

    XCTAssertEqual(ModelDownloadRecord(relativePath: path, downloadId: 100, sha256: goodHash, sizeBytes: Int64(content.count)), old)
    XCTAssertEqual([], old!.urls)
    XCTAssertEqual(0, old!.urlIndex)
  }

  func testADownloadStartedByTheReleasedAppFailsAsBeforeAndFinishesAsBefore() {
    store.put(ModelDownloadRecord.decode(path, "100|\(goodHash)|\(content.count)")!)
    transport.rows[100] = DownloadRow(status: DownloadCodes.statusFailed, reason: 503, bytesSoFar: 0, totalBytes: -1, localPath: nil)

    let failed = stateOf()

    XCTAssertEqual(ModelFileStateResolver.stateFailed, failed.state)
    XCTAssertEqual("http_503", failed.reason)
    XCTAssertTrue(transport.enqueued.isEmpty)

    write(partialFile, content)
    transport.rows[100] = DownloadRow(
      status: DownloadCodes.statusSuccessful, reason: 0, bytesSoFar: Int64(content.count), totalBytes: Int64(content.count),
      localPath: nil)

    XCTAssertEqual(ModelFileStateResolver.stateReady, stateOf().state)
    XCTAssertTrue(store.records.isEmpty)
  }

  func testARecordWithAddressesRoundTripsWhateverTheTextHolds() {
    let record = ModelDownloadRecord(
      relativePath: path,
      downloadId: 7,
      sha256: goodHash,
      sizeBytes: 5,
      urls: ["https://a.example/f?x=1,2|3&y=%7C", "https://b.example/\u{00e9} f"],
      urlIndex: 1,
      title: "T\u{00ef}tle | with, separators",
      wifiOnly: false
    )

    XCTAssertEqual(record, ModelDownloadRecord.decode(path, record.encode()))
    let plain = ModelDownloadRecord(relativePath: path, downloadId: 1, sha256: goodHash, sizeBytes: 5)
    XCTAssertEqual(plain, ModelDownloadRecord.decode(path, plain.encode()))
  }

  func testMalformedRecordsAreIgnored() {
    for encoded in [
      "100|\(goodHash)", "100|\(goodHash)|5|0", "100|\(goodHash)|5|0|1", "100|\(goodHash)|5|x|1||",
      "100|\(goodHash)|5|-1|1||", "x|\(goodHash)|5|0|1||",
    ] {
      XCTAssertNil(ModelDownloadRecord.decode(path, encoded), encoded)
    }
  }
}
