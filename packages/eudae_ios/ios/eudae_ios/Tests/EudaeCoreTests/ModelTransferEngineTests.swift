// iOS only: ModelTransferEngine, the in-process counterpart of Android's DownloadManager behind
// ModelDownloadCoordinator. HTTP, the network and the clock are fakes; files and the transfer table
// are real, in a temporary folder.
import CryptoKit
import Foundation
import XCTest

@testable import EudaeCore

final class ModelTransferEngineTests: XCTestCase {
  private final class FakeTask: ModelHTTPTask {
    var cancelled = false
    func cancel() { cancelled = true }
  }

  private struct Request {
    let url: URL
    let headers: [String: String]
    let allowsExpensiveNetwork: Bool
    let events: ModelHTTPEvents
    let task: FakeTask
  }

  private final class FakeFetcher: ModelHTTPFetcher {
    var requests: [Request] = []

    func start(url: URL, headers: [String: String], allowsExpensiveNetwork: Bool, events: ModelHTTPEvents)
      -> ModelHTTPTask
    {
      let task = FakeTask()
      requests.append(
        Request(url: url, headers: headers, allowsExpensiveNetwork: allowsExpensiveNetwork, events: events, task: task))
      return task
    }
  }

  private final class FakeNetwork: ModelNetworkMonitor {
    var current = ModelNetworkPath(isSatisfied: true, isExpensive: false)
    var onChange: (() -> Void)?

    func set(_ path: ModelNetworkPath) {
      current = path
      onChange?()
    }
  }

  private static let wifi = ModelNetworkPath(isSatisfied: true, isExpensive: false)
  private static let cellular = ModelNetworkPath(isSatisfied: true, isExpensive: true)

  private let address = "https://huggingface.co/org/repo/resolve/abc/model.gguf"
  private let subPath = "model_downloads/model.gguf.part"
  private let body = Data((0..<100).map { UInt8($0) })

  private var tmp: TemporaryFolder!
  private var root: URL!
  private var tableFile: URL!
  private var fetcher: FakeFetcher!
  private var network: FakeNetwork!
  private var now: Int64 = 1_000_000
  private var wakes: [(delayMs: Int64, work: () -> Void)] = []
  private var freeSpace = Int64.max
  private var ended = 0
  private var activity: [Bool] = []
  private var engine: ModelTransferEngine!

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
    root = tmp.root.appendingPathComponent("models", isDirectory: true)
    tableFile = tmp.root.appendingPathComponent("state/\(FileModelTransferTableStore.fileName)")
    fetcher = FakeFetcher()
    network = FakeNetwork()
    engine = makeEngine()
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  /// A new engine on the same files and table, as after the end of the process.
  private func makeEngine() -> ModelTransferEngine {
    let engine = ModelTransferEngine(
      rootDir: root, table: FileModelTransferTableStore(file: tableFile), fetcher: fetcher, network: network,
      environment: ModelTransferEnvironment(
        nowMs: { [unowned self] in now },
        schedule: { [unowned self] delay, work in wakes.append((delay, work)) },
        random: { _ in 0 },
        freeSpaceBytes: { [unowned self] in freeSpace }
      ))
    engine.onTransferEnded = { [unowned self] in ended += 1 }
    engine.onActiveChanged = { [unowned self] in activity.append($0) }
    engine.start()
    return engine
  }

  private func enqueue(wifiOnly: Bool = true) throws -> Int64 {
    try engine.enqueue(ModelTransferRequest(url: address, destinationSubPath: subPath, title: "Model", wifiOnly: wifiOnly))
  }

  private var part: URL { root.appendingPathComponent(subPath) }
  private var last: Request { fetcher.requests.last! }

  private func row(_ id: Int64) -> DownloadRow { engine.query(id)! }

  @discardableResult
  private func respond(_ status: Int, _ headers: [String: String] = [:], to request: Request? = nil) -> Bool {
    (request ?? last).events.didReceive(ModelHTTPResponse(statusCode: status, headers: headers))
  }

  private func send(_ data: Data, to request: Request? = nil) {
    XCTAssertTrue((request ?? last).events.didReceive(data))
  }

  private func finish(_ failure: ModelHTTPFailure? = nil, request: Request? = nil) {
    (request ?? last).events.didComplete(failure)
  }

  private func fullHeaders(etag: String? = "\"v1\"") -> [String: String] {
    var headers = ["Content-Length": String(body.count)]
    if let etag { headers["ETag"] = etag }
    return headers
  }

  /// Runs every wake-up that is due by `now`.
  private func advance(byMs ms: Int64) {
    now += ms
    let due = wakes
    wakes = []
    for wake in due { wake.work() }
  }

  // ---- Starting and finishing ----

  func testATransferStartsAtOnceAndAsksForTheWholeFileUncompressed() throws {
    let id = try enqueue()

    XCTAssertEqual(1, fetcher.requests.count)
    XCTAssertEqual(URL(string: address), last.url)
    XCTAssertEqual(["Accept-Encoding": "identity"], last.headers)
    XCTAssertFalse(last.allowsExpensiveNetwork, "Wi-Fi only must not use mobile data even before the monitor sees it")
    XCTAssertEqual(DownloadCodes.statusRunning, row(id).status)
    XCTAssertEqual(-1, row(id).totalBytes)
    XCTAssertEqual(part.path, row(id).localPath)
    XCTAssertEqual([true], activity)
  }

  func testATransferAllowedOnMobileDataMayUseAnExpensiveNetwork() throws {
    _ = try enqueue(wifiOnly: false)

    XCTAssertTrue(last.allowsExpensiveNetwork)
  }

  func testTheBodyIsStreamedToThePartFileAndTheTransferEndsSuccessful() throws {
    let id = try enqueue()

    XCTAssertTrue(respond(200, fullHeaders()))
    send(body.prefix(40))
    XCTAssertEqual(40, row(id).bytesSoFar)
    XCTAssertEqual(Int64(body.count), row(id).totalBytes)
    send(body.suffix(60))
    finish()

    XCTAssertEqual(
      DownloadRow(
        status: DownloadCodes.statusSuccessful, reason: 0, bytesSoFar: 100, totalBytes: 100, localPath: part.path),
      row(id))
    XCTAssertEqual(body, fileBytes(part))
    XCTAssertEqual(1, ended)
    XCTAssertEqual([true, false], activity)
  }

  func testRemoveStopsTheRequestDeletesThePartFileAndForgetsTheTransfer() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(10))

    engine.remove(id)

    XCTAssertTrue(last.task.cancelled)
    XCTAssertFalse(fileExists(part))
    XCTAssertNil(engine.query(id))
    XCTAssertFalse(last.events.didReceive(body), "a request of a removed transfer is told to stop")
    XCTAssertEqual(0, ended)
    XCTAssertEqual([true, false], activity)
  }

  func testIdsAreNeverGivenTwiceAcrossTheEndOfTheProcess() throws {
    let first = try enqueue()
    engine = makeEngine()

    XCTAssertEqual(first + 1, try enqueue())
  }

  func testOnlyHttpsAndHttpAddressesAreAccepted() {
    XCTAssertThrowsError(
      try engine.enqueue(ModelTransferRequest(url: "ftp://x/y", destinationSubPath: subPath, title: "", wifiOnly: true)))
    XCTAssertTrue(fetcher.requests.isEmpty)
  }

  // ---- The network (the Wi-Fi rule) ----

  func testAWifiOnlyTransferOnMobileDataStaysQueuedUntilWifi() throws {
    network.current = Self.cellular
    let id = try enqueue()

    XCTAssertTrue(fetcher.requests.isEmpty)
    XCTAssertEqual(DownloadCodes.statusPending, row(id).status)

    network.set(Self.wifi)

    XCTAssertEqual(1, fetcher.requests.count)
    XCTAssertEqual(DownloadCodes.statusRunning, row(id).status)
  }

  func testWithoutANetworkATransferStaysQueued() throws {
    network.current = .none
    let id = try enqueue(wifiOnly: false)

    XCTAssertTrue(fetcher.requests.isEmpty)
    XCTAssertEqual(DownloadCodes.statusPending, row(id).status)
  }

  func testLosingWifiPausesAWifiOnlyTransferAsWaitingForWifiAndWifiResumesIt() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(30))

    network.set(Self.cellular)

    XCTAssertTrue(fetcher.requests[0].task.cancelled)
    XCTAssertEqual(DownloadCodes.statusPaused, row(id).status)
    XCTAssertEqual(DownloadCodes.pausedQueuedForWifi, row(id).reason)
    XCTAssertEqual(30, row(id).bytesSoFar)
    XCTAssertEqual(1, fetcher.requests.count)

    network.set(Self.wifi)

    XCTAssertEqual(2, fetcher.requests.count)
    XCTAssertEqual(
      ["Accept-Encoding": "identity", "Range": "bytes=30-", "If-Match": "\"v1\""], last.headers)
    XCTAssertTrue(respond(206, ["Content-Length": "70"]))
    send(body.suffix(70))
    finish()
    XCTAssertEqual(DownloadCodes.statusSuccessful, row(id).status)
    XCTAssertEqual(body, fileBytes(part))
  }

  func testLosingTheNetworkPausesATransferAsWaitingForANetwork() throws {
    let id = try enqueue(wifiOnly: false)
    respond(200, fullHeaders())
    send(body.prefix(30))

    network.set(.none)

    XCTAssertEqual(DownloadCodes.statusPaused, row(id).status)
    XCTAssertEqual(DownloadCodes.pausedWaitingForNetwork, row(id).reason)
  }

  func testAMobileDataTransferIsNotStoppedByMobileData() throws {
    let id = try enqueue(wifiOnly: false)
    respond(200, fullHeaders())

    network.set(Self.cellular)

    XCTAssertEqual(DownloadCodes.statusRunning, row(id).status)
    XCTAssertFalse(fetcher.requests[0].task.cancelled)
  }

  // ---- Resuming and retrying ----

  func testABrokenConnectionPausesToRetryAndResumesWithRangeAndIfMatch() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(25))

    finish(.network)

    XCTAssertEqual(DownloadCodes.statusPaused, row(id).status)
    XCTAssertEqual(DownloadCodes.pausedWaitingToRetry, row(id).reason)
    XCTAssertEqual(1, fetcher.requests.count)
    XCTAssertEqual([30_000], wakes.map(\.delayMs))

    advance(byMs: 30_000)

    XCTAssertEqual(2, fetcher.requests.count)
    XCTAssertEqual(["Accept-Encoding": "identity", "Range": "bytes=25-", "If-Match": "\"v1\""], last.headers)
    respond(206, ["Content-Length": "75"])
    send(body.suffix(75))
    finish()
    XCTAssertEqual(body, fileBytes(part))
    XCTAssertEqual(DownloadCodes.statusSuccessful, row(id).status)
  }

  func testABodyThatEndsShortIsABrokenConnection() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(50))

    finish()

    XCTAssertEqual(DownloadCodes.statusPaused, row(id).status)
    XCTAssertEqual(DownloadCodes.pausedWaitingToRetry, row(id).reason)
    XCTAssertEqual(0, ended)
  }

  func testWithoutAnETagWrittenBytesCannotBeResumed() throws {
    let id = try enqueue()
    respond(200, fullHeaders(etag: nil))
    send(body.prefix(25))

    finish(.network)

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(DownloadCodes.errorCannotResume, row(id).reason)
    XCTAssertEqual(1, ended)
  }

  func testAServerThatIgnoresRangeEndsTheTransferAsCannotResume() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(25))
    finish(.network)
    advance(byMs: 30_000)

    XCTAssertFalse(respond(200, fullHeaders()))

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(DownloadCodes.errorCannotResume, row(id).reason)
    XCTAssertEqual(25, fileLength(part), "nothing of the second answer is written")
  }

  func testA503IsRetriedAfterItsRetryAfterAndFailsAfterFiveAttemptsWithoutProgress() throws {
    let id = try enqueue()

    for attempt in 1...4 {
      XCTAssertFalse(respond(503, ["Retry-After": "120"]))
      XCTAssertEqual(DownloadCodes.statusPaused, row(id).status, "attempt \(attempt)")
      XCTAssertEqual(DownloadCodes.pausedWaitingToRetry, row(id).reason, "attempt \(attempt)")
      XCTAssertEqual(120_000, wakes.last?.delayMs, "attempt \(attempt)")
      advance(byMs: 120_000)
    }
    XCTAssertEqual(5, fetcher.requests.count)
    respond(503, ["Retry-After": "120"])

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(503, row(id).reason)
    XCTAssertEqual(1, ended)
  }

  func testA500WaitsLongerAfterEachFailure() throws {
    _ = try enqueue()

    respond(500)
    advance(byMs: 30_000)
    respond(500)

    XCTAssertEqual([60_000], wakes.map(\.delayMs))
  }

  func testProgressResetsTheCountOfFailures() throws {
    let id = try enqueue()
    respond(503)
    advance(byMs: 30_000)
    respond(503)
    advance(byMs: 60_000)
    respond(200, fullHeaders())
    send(body.prefix(10))

    finish(.network)

    XCTAssertEqual([30_000], wakes.map(\.delayMs), "one failure counted again after progress")
    XCTAssertEqual(DownloadCodes.statusPaused, row(id).status)
  }

  func testAClientErrorFailsAtOnceWithItsCode() throws {
    let id = try enqueue()

    XCTAssertFalse(respond(404))

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(404, row(id).reason)
    XCTAssertEqual(1, ended)
    XCTAssertTrue(wakes.isEmpty)
  }

  func testNotEnoughSpaceForTheAnnouncedLengthFails() throws {
    freeSpace = Int64(body.count) - 1
    let id = try enqueue()

    XCTAssertFalse(respond(200, fullHeaders()))

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(DownloadCodes.errorInsufficientSpace, row(id).reason)
  }

  // ---- Redirects ----

  func testARedirectIsFollowedWithTheSameRequestAndTheOldAnswerIsIgnored() throws {
    let id = try enqueue()
    let firstRequest = last

    XCTAssertFalse(respond(302, ["Location": "https://cdn.example/blob?sig=1"]))

    XCTAssertEqual(2, fetcher.requests.count)
    XCTAssertEqual(URL(string: "https://cdn.example/blob?sig=1"), last.url)
    XCTAssertEqual(["Accept-Encoding": "identity"], last.headers)
    finish(.cancelled, request: firstRequest)
    XCTAssertEqual(DownloadCodes.statusRunning, row(id).status)
    respond(200, fullHeaders())
    send(body)
    finish()
    XCTAssertEqual(DownloadCodes.statusSuccessful, row(id).status)
  }

  func testFourRedirectsAreFollowedAndAFifthIsTooMany() throws {
    let id = try enqueue()
    for hop in 1...4 {
      respond(307, ["Location": "/hop\(hop)"])
    }
    XCTAssertEqual(5, fetcher.requests.count)
    XCTAssertEqual(URL(string: "https://huggingface.co/hop4"), last.url)

    respond(301, ["Location": "/hop5"])

    XCTAssertEqual(5, fetcher.requests.count)
    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(DownloadCodes.errorTooManyRedirects, row(id).reason)
  }

  func testARedirectToPlainHttpIsRefusedAsAndroidRefusesCleartext() throws {
    let id = try enqueue()

    respond(302, ["Location": "http://cdn.example/blob"])

    XCTAssertEqual(1, fetcher.requests.count)
    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(400, row(id).reason)
  }

  func testA308IsAnUnhandledCode() throws {
    let id = try enqueue()

    respond(308, ["Location": "https://cdn.example/blob"])

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(DownloadCodes.errorUnhandledHttpCode, row(id).reason)
  }

  // ---- The app's background time ----

  func testWhenTheBackgroundTimeEndsTransfersPauseToRetryAndResumeWhenTheAppIsBack() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(40))

    engine.suspend()

    XCTAssertTrue(fetcher.requests[0].task.cancelled)
    XCTAssertEqual(DownloadCodes.statusPaused, row(id).status)
    XCTAssertEqual(DownloadCodes.pausedWaitingToRetry, row(id).reason)
    XCTAssertEqual([true, false], activity)
    network.set(Self.wifi)
    _ = try enqueue()
    XCTAssertEqual(1, fetcher.requests.count, "nothing starts while the app has no time")

    engine.resume()

    XCTAssertEqual(3, fetcher.requests.count)
    XCTAssertEqual("bytes=40-", fetcher.requests[1].headers["Range"])
  }

  // ---- The end of the process ----

  func testATransferCutOffByTheEndOfTheProcessResumesFromItsPartFile() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body.prefix(60))
    let requestsBefore = fetcher.requests.count

    engine = makeEngine()

    XCTAssertEqual(requestsBefore + 1, fetcher.requests.count)
    XCTAssertEqual(["Accept-Encoding": "identity", "Range": "bytes=60-", "If-Match": "\"v1\""], last.headers)
    XCTAssertEqual(DownloadCodes.statusRunning, row(id).status)
    XCTAssertEqual(60, row(id).bytesSoFar)
  }

  func testATransferWithoutAnETagCutOffByTheEndOfTheProcessCannotResume() throws {
    let id = try enqueue()
    respond(200, fullHeaders(etag: nil))
    send(body.prefix(60))

    engine = makeEngine()

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(DownloadCodes.errorCannotResume, row(id).reason)
  }

  func testAWholeFileCutOffBeforeItsEndIsSuccessfulWithoutAskingForMore() throws {
    let id = try enqueue()
    respond(200, fullHeaders())
    send(body)
    let requestsBefore = fetcher.requests.count

    engine = makeEngine()

    XCTAssertEqual(requestsBefore, fetcher.requests.count)
    XCTAssertEqual(DownloadCodes.statusSuccessful, row(id).status)
  }

  func testFinishedRowsAreKeptUntilRemovedAsDownloadManagerKeepsThem() throws {
    let id = try enqueue()
    respond(404)

    engine = makeEngine()

    XCTAssertEqual(DownloadCodes.statusFailed, row(id).status)
    XCTAssertEqual(404, row(id).reason)
  }

  // ---- With the coordinator ----

  func testTheCoordinatorAndTheEngineTakeAFileFromItsSecondAddressToReady() throws {
    let content = body
    let sha = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
    let store = FileModelDownloadRecordStore(file: tmp.root.appendingPathComponent("state/records.plist"))
    let coordinator = ModelDownloadCoordinator(
      rootDir: root, store: store, transport: engine, freeSpaceBytes: { Int64.max },
      hasher: Sha256Verifier().hexDigest, runVerification: { $0() }, onChanged: {}, log: { _ in })
    engine.onTransferEnded = { coordinator.reconcile() }
    let query = [ModelFileQuery(relativePath: "model.gguf", sizeBytes: Int64(content.count))]

    XCTAssertTrue(
      try coordinator.download(
        ModelDownloadRequest(
          relativePath: "model.gguf", urls: [address, "https://models.example/model.gguf"], sha256: sha,
          sizeBytes: Int64(content.count), title: "Model", wifiOnly: true)))
    XCTAssertEqual("running", try coordinator.status(query)[0].state)
    respond(404)
    // The engine starts the next address at once (Android's row would read queued until the system starts it).
    XCTAssertEqual("running", try coordinator.status(query)[0].state)
    XCTAssertEqual(2, fetcher.requests.count)
    XCTAssertEqual(URL(string: "https://models.example/model.gguf"), last.url)
    respond(200, ["Content-Length": String(content.count), "ETag": "\"m\""])
    send(content)
    finish()

    XCTAssertEqual("ready", try coordinator.status(query)[0].state)
    XCTAssertEqual(content, fileBytes(root.appendingPathComponent("model.gguf")))
    XCTAssertFalse(fileExists(part))
    XCTAssertTrue(store.all().isEmpty)
  }
}
