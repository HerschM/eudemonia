import Foundation

/// One HTTP response as a model transfer sees it; header names are lower case.
public struct ModelHTTPResponse: Equatable {
  public let statusCode: Int
  public let headers: [String: String]

  public init(statusCode: Int, headers: [String: String]) {
    self.statusCode = statusCode
    self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
  }

  public func header(_ name: String) -> String? { headers[name.lowercased()] }
}

/// How a request ended other than with its whole body.
public enum ModelHTTPFailure: Error, Equatable {
  /// The connection could not be made or broke (Java's `IOException`).
  case network
  case cancelled
}

public protocol ModelHTTPTask: AnyObject {
  func cancel()
}

/// The events of one request, in order and on one queue: the response once, then the body in chunks,
/// then the end. Returning false from either `didReceive` stops the request.
public protocol ModelHTTPEvents: AnyObject {
  func didReceive(_ response: ModelHTTPResponse) -> Bool
  func didReceive(_ data: Data) -> Bool
  func didComplete(_ failure: ModelHTTPFailure?)
}

/// Makes one GET request; it follows no redirect itself (a 3xx arrives as the response), so the
/// transfer applies Android's redirect rules. Without `allowsExpensiveNetwork` the request must fail
/// rather than use an expensive network, even before the network monitor has reported the change.
public protocol ModelHTTPFetcher: AnyObject {
  func start(url: URL, headers: [String: String], allowsExpensiveNetwork: Bool, events: ModelHTTPEvents)
    -> ModelHTTPTask
}

/// What the engine needs from the world besides the network and HTTP; replaced in tests.
public struct ModelTransferEnvironment {
  public var nowMs: () -> Int64
  /// Runs `work` once after `delayMs`, on any queue.
  public var schedule: (_ delayMs: Int64, _ work: @escaping () -> Void) -> Void
  /// A random number in `0..<upperBound`.
  public var random: (_ upperBound: Int) -> Int
  public var freeSpaceBytes: () -> Int64

  public init(
    nowMs: @escaping () -> Int64,
    schedule: @escaping (Int64, @escaping () -> Void) -> Void,
    random: @escaping (Int) -> Int,
    freeSpaceBytes: @escaping () -> Int64
  ) {
    self.nowMs = nowMs
    self.schedule = schedule
    self.random = random
    self.freeSpaceBytes = freeSpaceBytes
  }
}

/// The iOS transport of the model files: what Android's `DownloadManager` does for
/// `ModelDownloadCoordinator`, inside the app's process. Each transfer streams into its part file,
/// resumes from the part file's end with a `Range` request (and `If-Match` on the file's ETag), and
/// treats HTTP answers, redirects, retries and the network as `DownloadThread` does
/// (`ModelTransferPolicy`, `ModelTransferNetworkRule`). Rows are kept in `table` so a transfer that
/// was cut off by the end of the process resumes when the engine starts again.
///
/// Unlike `DownloadManager` it runs only while the app does: `suspend()` (the app's background time
/// ran out) pauses every running transfer as waiting to retry, and `resume()` starts them again.
///
/// Thread-safe; the callbacks run outside the engine's lock, possibly on the caller's thread, and
/// must not block.
public final class ModelTransferEngine: ModelDownloadTransport {
  /// A transfer ended, successful or failed (Android's `ACTION_DOWNLOAD_COMPLETE`).
  public var onTransferEnded: (() -> Void)?
  /// Whether any transfer is moving data now.
  public var onActiveChanged: ((Bool) -> Void)?

  private let rootDir: URL
  private let tableStore: ModelTransferTableStore
  private let fetcher: ModelHTTPFetcher
  private let network: ModelNetworkMonitor
  private let env: ModelTransferEnvironment
  private let lock = NSRecursiveLock()

  private var table: ModelTransferTable
  private var attempts: [Int64: Attempt] = [:]
  private var suspended = false
  private var started = false
  private var wakeAtMs: Int64?
  private var reportedActive = false
  private var effects: [() -> Void] = []

  public init(
    rootDir: URL, table tableStore: ModelTransferTableStore, fetcher: ModelHTTPFetcher, network: ModelNetworkMonitor,
    environment: ModelTransferEnvironment
  ) {
    self.rootDir = rootDir
    self.tableStore = tableStore
    self.fetcher = fetcher
    self.network = network
    env = environment
    table = tableStore.load() ?? ModelTransferTable()
    recoverAfterProcessEnd()
  }

  /// Listens to the network and starts whatever may run. Call once the callbacks are set.
  public func start() {
    network.onChange = { [weak self] in self?.networkChanged() }
    locked {
      started = true
      pump()
    }
  }

  // MARK: ModelDownloadTransport

  public func enqueue(_ request: ModelTransferRequest) throws -> Int64 {
    guard let url = URL(string: request.url), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http"
    else { throw ModelFilesArgumentError("Can only download HTTP/HTTPS URIs") }
    return locked {
      let id = table.nextId
      table.nextId += 1
      table.rows.append(
        ModelTransferRow(
          id: id, url: request.url, destinationSubPath: request.destinationSubPath, title: request.title,
          wifiOnly: request.wifiOnly))
      save()
      pump()
      return id
    }
  }

  public func query(_ downloadId: Int64) -> DownloadRow? {
    locked {
      guard let row = row(downloadId) else { return nil }
      return DownloadRow(
        status: row.status, reason: row.reason, bytesSoFar: attempts[downloadId]?.current ?? row.bytesSoFar,
        totalBytes: row.totalBytes, localPath: destination(row).path)
    }
  }

  public func remove(_ downloadId: Int64) {
    locked {
      guard let index = table.rows.firstIndex(where: { $0.id == downloadId }) else { return }
      let row = table.rows.remove(at: index)
      if let attempt = attempts.removeValue(forKey: downloadId) { attempt.close() }
      deleteFile(destination(row))
      save()
      reportActivity()
    }
  }

  // MARK: The app's life

  /// The app's time ran out: every running transfer pauses as waiting to retry, nothing starts.
  public func suspend() {
    locked {
      suspended = true
      for attempt in Array(attempts.values) { end(attempt, .suspended) }
    }
  }

  /// The app is back: paused transfers start again.
  public func resume() {
    locked {
      suspended = false
      pump()
    }
  }

  func networkChanged() {
    locked {
      let path = network.current
      for attempt in Array(attempts.values) {
        guard let row = row(attempt.id) else { continue }
        // As Android stops a job whose network constraint is lost: a broken connection.
        if ModelTransferNetworkRule.blockedReason(wifiOnly: row.wifiOnly, path: path) != nil {
          end(attempt, .stop(.httpDataError))
        }
      }
      pump()
    }
  }

  // MARK: Scheduling

  private func recoverAfterProcessEnd() {
    for index in table.rows.indices where !table.rows[index].isFinal {
      var row = table.rows[index]
      row.bytesSoFar = regularFileLength(destination(row)) ?? 0
      if row.status == DownloadCodes.statusRunning {
        // Cut off with the process: resumable only when the file can be checked to be the same.
        if row.etag == nil && row.bytesSoFar > 0 {
          row.status = DownloadCodes.statusFailed
          row.reason = DownloadCodes.errorCannotResume
        } else {
          row.status = DownloadCodes.statusPaused
          row.reason = DownloadCodes.pausedWaitingToRetry
          row.retryAtMs = 0
        }
      }
      table.rows[index] = row
    }
    tableStore.save(table)
  }

  /// Starts every waiting transfer that may run now; remembers when the next one may.
  private func pump() {
    defer { reportActivity() }
    guard started, !suspended else { return }
    let now = env.nowMs()
    let path = network.current
    for row in table.rows where attempts[row.id] == nil {
      guard row.status == DownloadCodes.statusPending || row.status == DownloadCodes.statusPaused else { continue }
      if ModelTransferNetworkRule.blockedReason(wifiOnly: row.wifiOnly, path: path) != nil { continue }
      if row.status == DownloadCodes.statusPaused && row.reason == DownloadCodes.pausedWaitingToRetry
        && row.retryAtMs > now
      {
        scheduleWake(at: row.retryAtMs, now: now)
        continue
      }
      startAttempt(row.id)
    }
  }

  private func scheduleWake(at atMs: Int64, now: Int64) {
    if let wakeAtMs, wakeAtMs <= atMs { return }
    wakeAtMs = atMs
    env.schedule(max(atMs - now, 0)) { [weak self] in
      guard let self else { return }
      self.locked {
        if self.wakeAtMs == atMs { self.wakeAtMs = nil }
        self.pump()
      }
    }
  }

  private func startAttempt(_ id: Int64) {
    guard var row = row(id) else { return }
    let file = destination(row)
    var offset = regularFileLength(file) ?? 0
    if row.totalBytes > 0 && offset > row.totalBytes {
      // More than the file: nothing of it can be trusted.
      deleteFile(file)
      offset = 0
    }
    if offset == 0 { row.etag = nil }
    row.bytesSoFar = offset
    let attempt = Attempt(id: id, url: URL(string: row.url)!, offset: offset)
    attempts[id] = attempt
    if row.totalBytes > 0 && offset == row.totalBytes {
      // The whole file arrived before the process ended; asking for more would be answered 416.
      update(row)
      end(attempt, .success)
      return
    }
    row.status = DownloadCodes.statusRunning
    row.reason = 0
    update(row)
    save()
    send(attempt, row)
  }

  private func send(_ attempt: Attempt, _ row: ModelTransferRow) {
    attempt.requests += 1
    attempt.serial += 1
    attempt.task = fetcher.start(
      url: attempt.url, headers: ModelTransferPolicy.requestHeaders(offset: attempt.offset, etag: row.etag),
      allowsExpensiveNetwork: !row.wifiOnly,
      events: RequestEvents(engine: self, attempt: attempt, serial: attempt.serial))
  }

  // MARK: One request's events

  fileprivate func response(_ response: ModelHTTPResponse, attempt: Attempt, serial: Int) -> Bool {
    locked {
      guard isCurrent(attempt, serial), var row = row(attempt.id) else { return false }
      switch ModelTransferPolicy.classify(statusCode: response.statusCode, resuming: attempt.offset > 0) {
      case .redirect:
        guard attempt.requests < ModelTransferPolicy.maxRequestsPerAttempt else {
          end(attempt, .stop(.tooManyRedirects))
          return false
        }
        switch ModelTransferPolicy.redirectTarget(location: response.header("Location"), from: attempt.url) {
        case .failure(let stop):
          end(attempt, .stop(stop))
        case .success(let target):
          attempt.url = target
          send(attempt, row)
        }
        return false
      case .stop(let stop):
        if stop == .http(503) {
          attempt.retryAfterSeconds = ModelTransferPolicy.retryAfterSeconds(
            header: response.header("Retry-After"),
            spread: Int64(env.random(Int(ModelTransferPolicy.minRetryAfterSeconds) + 1)))
        }
        end(attempt, .stop(stop))
        return false
      case .body(let partial):
        if !partial {
          row.totalBytes = response.header("Content-Length").flatMap { Int64($0.trimmingCharacters(in: .whitespaces)) } ?? -1
          row.etag = response.header("ETag")
          attempt.current = 0
          update(row)
          save()
        }
        if row.totalBytes > 0 && env.freeSpaceBytes() < row.totalBytes - attempt.current {
          end(attempt, .stop(.insufficientSpace))
          return false
        }
        guard let handle = openForWriting(destination(row), at: attempt.current) else {
          end(attempt, .stop(.fileError))
          return false
        }
        attempt.handle = handle
        return true
      }
    }
  }

  fileprivate func data(_ chunk: Data, attempt: Attempt, serial: Int) -> Bool {
    locked {
      guard isCurrent(attempt, serial), let handle = attempt.handle else { return false }
      do {
        try handle.write(contentsOf: chunk)
      } catch {
        end(attempt, .stop(ModelTransferEngine.isOutOfSpace(error) ? .insufficientSpace : .fileError))
        return false
      }
      attempt.current += Int64(chunk.count)
      if !chunk.isEmpty { attempt.madeProgress = true }
      return true
    }
  }

  fileprivate func complete(_ failure: ModelHTTPFailure?, attempt: Attempt, serial: Int) {
    locked {
      guard isCurrent(attempt, serial), let row = row(attempt.id) else { return }
      guard failure == nil, attempt.handle != nil else {
        end(attempt, .stop(.httpDataError))
        return
      }
      // Ended early: the connection broke without saying so.
      if row.totalBytes != -1 && attempt.current != row.totalBytes {
        end(attempt, .stop(.httpDataError))
        return
      }
      end(attempt, .success)
    }
  }

  private func isCurrent(_ attempt: Attempt, _ serial: Int) -> Bool {
    attempts[attempt.id] === attempt && attempt.serial == serial
  }

  // MARK: How an attempt ends

  private enum Ending {
    case success
    case suspended
    case stop(ModelTransferStop)
  }

  /// The row's next state after `attempt` ended, by `DownloadThread`'s rules.
  private func end(_ attempt: Attempt, _ ending: Ending) {
    attempts.removeValue(forKey: attempt.id)
    attempt.close()
    guard var row = row(attempt.id) else { return }
    row.bytesSoFar = attempt.current
    let now = env.nowMs()
    switch ending {
    case .success:
      row.status = DownloadCodes.statusSuccessful
      row.reason = 0
      row.numFailed = 0
      if row.totalBytes <= 0 { row.totalBytes = attempt.current }
    case .suspended:
      if row.etag == nil && attempt.madeProgress {
        fail(&row, .cannotResume)
      } else {
        row.status = DownloadCodes.statusPaused
        row.reason = DownloadCodes.pausedWaitingToRetry
        row.retryAtMs = now
      }
    case .stop(let stop):
      guard stop.isRetryable else {
        fail(&row, stop)
        break
      }
      row.numFailed = attempt.madeProgress ? 1 : row.numFailed + 1
      guard row.numFailed < ModelTransferPolicy.maxRetries else {
        fail(&row, stop)
        break
      }
      // Without an ETag nothing proves that what follows belongs to what was written.
      if row.etag == nil && attempt.madeProgress {
        fail(&row, .cannotResume)
        break
      }
      let intact = ModelTransferNetworkRule.blockedReason(wifiOnly: row.wifiOnly, path: network.current) == nil
      row.status = DownloadCodes.statusPaused
      if intact {
        row.reason = DownloadCodes.pausedWaitingToRetry
        row.retryAtMs =
          now
          + ModelTransferPolicy.retryDelayMs(
            numFailed: row.numFailed, retryAfterSeconds: attempt.retryAfterSeconds, fuzz: env.random(1000))
      } else {
        row.reason = row.wifiOnly ? DownloadCodes.pausedQueuedForWifi : DownloadCodes.pausedWaitingForNetwork
      }
    }
    update(row)
    save()
    if row.isFinal { effects.append { [weak self] in self?.onTransferEnded?() } }
    pump()
  }

  private func fail(_ row: inout ModelTransferRow, _ stop: ModelTransferStop) {
    row.status = DownloadCodes.statusFailed
    row.reason = stop.reason
  }

  // MARK: Helpers

  private func row(_ id: Int64) -> ModelTransferRow? {
    table.rows.first { $0.id == id }
  }

  private func update(_ row: ModelTransferRow) {
    guard let index = table.rows.firstIndex(where: { $0.id == row.id }) else { return }
    table.rows[index] = row
  }

  private func save() {
    tableStore.save(table)
  }

  private func destination(_ row: ModelTransferRow) -> URL {
    rootDir.appendingPathComponent(row.destinationSubPath)
  }

  private func reportActivity() {
    let active = !attempts.isEmpty
    guard active != reportedActive else { return }
    reportedActive = active
    effects.append { [weak self] in self?.onActiveChanged?(active) }
  }

  /// Runs `body` under the lock, then the callbacks it queued, outside the lock.
  private func locked<T>(_ body: () throws -> T) rethrows -> T {
    lock.lock()
    let value: T
    do {
      value = try body()
    } catch {
      lock.unlock()
      runEffects()
      throw error
    }
    lock.unlock()
    runEffects()
    return value
  }

  private func runEffects() {
    lock.lock()
    let pending = effects
    effects = []
    lock.unlock()
    for effect in pending { effect() }
  }

  private func openForWriting(_ file: URL, at offset: Int64) -> FileHandle? {
    do {
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      if !FileManager.default.fileExists(atPath: file.path) {
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { return nil }
      }
      let handle = try FileHandle(forWritingTo: file)
      try handle.truncate(atOffset: UInt64(offset))
      try handle.seek(toOffset: UInt64(offset))
      return handle
    } catch {
      return nil
    }
  }

  static func isOutOfSpace(_ error: Error) -> Bool {
    let error = error as NSError
    if error.domain == NSCocoaErrorDomain && error.code == NSFileWriteOutOfSpaceError { return true }
    if error.domain == NSPOSIXErrorDomain && error.code == Int(ENOSPC) { return true }
    if let underlying = error.userInfo[NSUnderlyingErrorKey] as? Error { return isOutOfSpace(underlying) }
    return false
  }
}

/// One attempt of one transfer: its requests (redirects included) until it ends.
private final class Attempt {
  let id: Int64
  var url: URL
  /// Where the part file ended when the attempt started; above 0 the attempt resumes.
  let offset: Int64
  var current: Int64
  var requests = 0
  var serial = 0
  var madeProgress = false
  var retryAfterSeconds: Int64?
  var handle: FileHandle?
  var task: ModelHTTPTask?

  init(id: Int64, url: URL, offset: Int64) {
    self.id = id
    self.url = url
    self.offset = offset
    current = offset
  }

  func close() {
    task?.cancel()
    task = nil
    try? handle?.close()
    handle = nil
  }
}

/// Routes one request's events to the engine; events of a request the attempt has moved past are dropped.
private final class RequestEvents: ModelHTTPEvents {
  private weak var engine: ModelTransferEngine?
  private let attempt: Attempt
  private let serial: Int

  init(engine: ModelTransferEngine, attempt: Attempt, serial: Int) {
    self.engine = engine
    self.attempt = attempt
    self.serial = serial
  }

  func didReceive(_ response: ModelHTTPResponse) -> Bool {
    engine?.response(response, attempt: attempt, serial: serial) ?? false
  }

  func didReceive(_ data: Data) -> Bool {
    engine?.data(data, attempt: attempt, serial: serial) ?? false
  }

  func didComplete(_ failure: ModelHTTPFailure?) {
    engine?.complete(failure, attempt: attempt, serial: serial)
  }
}
