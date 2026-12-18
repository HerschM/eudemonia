import Foundation

/// One transfer to hand to the transport; `destinationSubPath` is relative to the models root.
public struct ModelTransferRequest: Equatable {
  public let url: String
  public let destinationSubPath: String
  public let title: String
  public let wifiOnly: Bool

  public init(url: String, destinationSubPath: String, title: String, wifiOnly: Bool) {
    self.url = url
    self.destinationSubPath = destinationSubPath
    self.title = title
    self.wifiOnly = wifiOnly
  }
}

/// The part of a download service the model file logic uses: Android's `DownloadManager`, or on iOS
/// `ModelTransferEngine`, which behaves as it does.
public protocol ModelDownloadTransport: AnyObject {
  func enqueue(_ request: ModelTransferRequest) throws -> Int64

  /// The row for `downloadId`, or nil when the transport no longer knows it.
  func query(_ downloadId: Int64) -> DownloadRow?

  /// Forgets the transfer and deletes whatever file the transport still has for it.
  func remove(_ downloadId: Int64)
}

/// Downloads, verifies and places the on-device model files below `rootDir`; the same rules, order
/// and failure reasons as `ModelDownloadCoordinator.kt`.
///
/// A file's identity is its relative path below `rootDir`. The transport writes to
/// `model_downloads/<relativePath>.part`; the file only takes its final name after its length and
/// SHA-256 match, so a file at the final path is never a half or corrupt download. Records live in
/// `store` so a transfer that finished while nobody looked is finalised by the next `reconcile()`.
///
/// A file can have several addresses (Round 8, decision 16). When a transfer ends in the source's
/// fault (`ModelDownloadSourceFault`), or finishes as a copy that does not match the expected size or
/// SHA-256, and another address is left, the next one starts at once and the file keeps being
/// reported as downloading. That is decided where finished and failed rows are looked at, in
/// `reconcile()` (so also in `status(_:)`). A new `download(_:)` always starts at the first address.
///
/// Every method does disk I/O: call them off the main thread. Hashing runs through `runVerification`,
/// outside the lock, so `status(_:)` keeps answering while a large file verifies.
public final class ModelDownloadCoordinator {
  public static let partialDir = "model_downloads"
  static let partialSuffix = ".part"

  /// Left free beyond the file itself so a model download never fills the phone.
  public static let spaceHeadroomBytes: Int64 = 200 * 1024 * 1024

  private let rootDir: URL
  private let store: ModelDownloadRecordStore
  private let transport: ModelDownloadTransport
  private let freeSpaceBytes: () -> Int64
  private let hasher: (URL) throws -> String
  private let runVerification: (@escaping () -> Void) -> Void
  private let onChanged: () -> Void
  private let log: (String) -> Void

  // Kotlin's @Synchronized: reentrant, because delete() calls cancel().
  private let lock = NSRecursiveLock()

  private var verifying = Set<String>()

  /// Failures with no transfer row behind them; kept until the next download or cancel.
  private var failures: [String: String] = [:]

  public init(
    rootDir: URL,
    store: ModelDownloadRecordStore,
    transport: ModelDownloadTransport,
    freeSpaceBytes: @escaping () -> Int64,
    hasher: @escaping (URL) throws -> String,
    runVerification: @escaping (@escaping () -> Void) -> Void,
    onChanged: @escaping () -> Void,
    log: @escaping (String) -> Void = { NSLog("ModelDownloads: \($0)") }
  ) {
    self.rootDir = rootDir
    self.store = store
    self.transport = transport
    self.freeSpaceBytes = freeSpaceBytes
    self.hasher = hasher
    self.runVerification = runVerification
    self.onChanged = onChanged
    self.log = log
  }

  /// True when a transfer was enqueued or is already active or ready; false when refused.
  public func download(_ request: ModelDownloadRequest) throws -> Bool {
    try synchronized {
      let rel = request.relativePath
      let finalFile = try finalFileFor(rel)
      try require(!request.urls.isEmpty, "urls must not be empty")
      try require(!request.urls.contains(where: ModelFilesChannelCodec.isBlank), "urls must not hold a blank address")
      try require(ModelDownloadCoordinator.isSha256Hex(request.sha256), "sha256 must be 64 hex characters")
      try require(request.sizeBytes > 0, "sizeBytes must be positive")

      failures.removeValue(forKey: rel)
      if regularFileLength(finalFile) == request.sizeBytes { return true }
      if verifying.contains(rel) { return true }
      if let existing = store.get(rel) {
        if let row = transport.query(existing.downloadId), row.status != DownloadCodes.statusFailed { return true }
        // Failed, or removed behind our back: start over.
        transport.remove(existing.downloadId)
        store.remove(rel)
      }

      if freeSpaceBytes() < request.sizeBytes + ModelDownloadCoordinator.spaceHeadroomBytes {
        failures[rel] = ModelFileStateResolver.reasonInsufficientSpace
        return false
      }

      let partial = try partialFileFor(rel)
      // A transport must never resume into a stale file of an earlier transfer.
      deleteFile(partial)
      try? FileManager.default.createDirectory(at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
      let id = try transport.enqueue(
        ModelTransferRequest(
          url: request.urls[0], destinationSubPath: partialSubPath(rel), title: request.title, wifiOnly: request.wifiOnly)
      )
      store.put(
        ModelDownloadRecord(
          relativePath: rel, downloadId: id, sha256: request.sha256.lowercased(), sizeBytes: request.sizeBytes,
          urls: request.urls, urlIndex: 0, title: request.title, wifiOnly: request.wifiOnly)
      )
      return true
    }
  }

  /// Stops the transfer, deletes its partial file and forgets it.
  public func cancel(_ relativePath: String) throws {
    try synchronized {
      let partial = try partialFileFor(relativePath)
      failures.removeValue(forKey: relativePath)
      if let record = store.get(relativePath) { transport.remove(record.downloadId) }
      store.remove(relativePath)
      // A verification still running for it finds no record and discards its result.
      verifying.remove(relativePath)
      deleteFile(partial)
    }
  }

  /// Removes the model file and anything still in flight for it.
  public func delete(_ relativePath: String) throws {
    try synchronized {
      let finalFile = try finalFileFor(relativePath)
      try cancel(relativePath)
      deleteFile(finalFile)
    }
  }

  /// Starts verification of every finished transfer not already being verified, and moves a transfer
  /// that failed through its source's fault to the next address of its file.
  public func reconcile() {
    synchronized {
      for record in store.all() {
        if verifying.contains(record.relativePath) { continue }
        guard let row = transport.query(record.downloadId) else { continue }
        if row.status == DownloadCodes.statusFailed {
          if record.hasNextAddress && ModelDownloadSourceFault.isSourceFault(row.reason) {
            let failure = ModelFileStateResolver.failedReason(row.reason)
            if !startNextAddress(record, why: String(row.reason)) { forget(record, as: failure) }
          }
          continue
        }
        if row.status != DownloadCodes.statusSuccessful { continue }
        guard let downloaded = downloadedFileFor(record.relativePath, row) else { continue }
        verifying.insert(record.relativePath)
        runVerification { [self] in verify(record, downloaded) }
      }
    }
  }

  /// The state of each of `files`, in the same order, after a `reconcile()`.
  public func status(_ files: [ModelFileQuery]) throws -> [ModelFileStatus] {
    for file in files { _ = try finalFileFor(file.relativePath) }
    reconcile()
    return try synchronized {
      try files.map { query in
        let rel = query.relativePath
        let finalFile = try finalFileFor(rel)
        let record = store.get(rel)
        return ModelFileStateResolver.resolve(
          ModelFileFacts(
            relativePath: rel,
            expectedSizeBytes: query.sizeBytes,
            finalLength: regularFileLength(finalFile),
            hasRecord: record != nil,
            row: record.flatMap { transport.query($0.downloadId) },
            verifying: verifying.contains(rel),
            rememberedFailure: failures[rel]
          )
        )
      }
    }
  }

  private enum Outcome { case match, sizeMismatch, hashMismatch, fileError }

  private func verify(_ record: ModelDownloadRecord, _ downloaded: URL) {
    let outcome: Outcome
    if let length = regularFileLength(downloaded) {
      if length != record.sizeBytes {
        outcome = .sizeMismatch
      } else if let digest = try? hasher(downloaded) {
        outcome = digest.caseInsensitiveCompare(record.sha256) == .orderedSame ? .match : .hashMismatch
      } else {
        outcome = .fileError
      }
    } else {
      outcome = .fileError
    }
    let finished: Bool = synchronized {
      let rel = record.relativePath
      // Cancelled or replaced while hashing: this result is about a transfer nobody wants.
      guard store.get(rel)?.downloadId == record.downloadId, verifying.contains(rel) else { return false }
      verifying.remove(rel)
      var movedOn = false
      if outcome == .match, let finalFile = try? finalFileFor(rel), placeFinal(downloaded, finalFile) {
        failures.removeValue(forKey: rel)
      } else {
        deleteFile(downloaded)
        let mismatch = outcome == .sizeMismatch || outcome == .hashMismatch
        // A wrong or damaged copy is the source's fault: the next address, when there is one.
        movedOn =
          mismatch && record.hasNextAddress
          && startNextAddress(record, why: outcome == .sizeMismatch ? "size" : "checksum")
        if !movedOn {
          failures[rel] = mismatch ? ModelFileStateResolver.reasonChecksum : ModelFileStateResolver.reasonFileError
        }
      }
      if !movedOn {
        // The file has been moved or deleted already, so this only drops the transport's entry.
        transport.remove(record.downloadId)
        store.remove(rel)
      }
      return true
    }
    if finished { onChanged() }
  }

  /// Replaces `record`'s transfer with one from its next address: the old transfer and its partial
  /// file go, the new one gets the same title and network choice and the record moves to it. `false`
  /// when the next transfer could not be started; the caller then reports the failure. `why` is the
  /// reason code for the log: never the address, which may carry a query string.
  private func startNextAddress(_ record: ModelDownloadRecord, why: String) -> Bool {
    let rel = record.relativePath
    let next = record.urlIndex + 1
    transport.remove(record.downloadId)
    if let partial = try? partialFileFor(rel) { deleteFile(partial) }
    let id: Int64
    do {
      id = try transport.enqueue(
        ModelTransferRequest(
          url: record.urls[next], destinationSubPath: partialSubPath(rel), title: record.title,
          wifiOnly: record.wifiOnly)
      )
    } catch {
      log("Model file \(rel): no transfer could start at address index \(next) after reason \(why): \(type(of: error))")
      return false
    }
    store.put(record.moved(toDownloadId: id, urlIndex: next))
    log("Model file \(rel): moving to address index \(next) of \(record.urls.count) after reason \(why)")
    return true
  }

  /// Drops `record` and remembers `failure` for it, so the file is reported failed as it was.
  private func forget(_ record: ModelDownloadRecord, as failure: String) {
    failures[record.relativePath] = failure
    store.remove(record.relativePath)
  }

  private func placeFinal(_ downloaded: URL, _ finalFile: URL) -> Bool {
    try? FileManager.default.createDirectory(at: finalFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    // rename(2) within one directory tree is atomic: readers see either no model or the whole verified one.
    if rename(downloaded.path, finalFile.path) == 0 { return true }
    deleteFile(finalFile)
    return rename(downloaded.path, finalFile.path) == 0
  }

  private func downloadedFileFor(_ relativePath: String, _ row: DownloadRow) -> URL? {
    guard let expected = try? partialFileFor(relativePath) else { return nil }
    if FileManager.default.fileExists(atPath: expected.path) { return expected }
    // A transport may report another name; accept it only inside the partial dir.
    guard let localPath = row.localPath else { return expected }
    let reported = URL(fileURLWithPath: localPath)
    let partialRoot = ModelDownloadCoordinator.canonicalPath(rootDir.appendingPathComponent(ModelDownloadCoordinator.partialDir)) + "/"
    return ModelDownloadCoordinator.canonicalPath(reported).hasPrefix(partialRoot) ? reported : expected
  }

  private func partialSubPath(_ relativePath: String) -> String {
    "\(ModelDownloadCoordinator.partialDir)/\(relativePath)\(ModelDownloadCoordinator.partialSuffix)"
  }

  private func partialFileFor(_ relativePath: String) throws -> URL {
    _ = try finalFileFor(relativePath)
    return rootDir.appendingPathComponent(partialSubPath(relativePath))
  }

  /// The final path of `relativePath`; rejects anything that could land outside `rootDir`.
  private func finalFileFor(_ relativePath: String) throws -> URL {
    let segments = relativePath.split(separator: "/", omittingEmptySubsequences: false)
    try require(
      !relativePath.isEmpty
        && !relativePath.hasPrefix("/")
        && !relativePath.contains("\\")
        && !relativePath.contains("\u{0}")
        && !segments.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." })
        && segments.first.map(String.init) != ModelDownloadCoordinator.partialDir,
      "Invalid model file path: \(relativePath)"
    )
    let file = rootDir.appendingPathComponent(relativePath)
    try require(
      ModelDownloadCoordinator.canonicalPath(file).hasPrefix(ModelDownloadCoordinator.canonicalPath(rootDir) + "/"),
      "Model file path escapes the models root: \(relativePath)"
    )
    return file
  }

  private func require(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw ModelFilesArgumentError(message()) }
  }

  private func synchronized<T>(_ body: () throws -> T) rethrows -> T {
    lock.lock()
    defer { lock.unlock() }
    return try body()
  }

  static func isSha256Hex(_ text: String) -> Bool {
    text.utf8.count == 64 && text.utf8.allSatisfy { byte in
      (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains(byte)
        || (UInt8(ascii: "A")...UInt8(ascii: "F")).contains(byte)
    }
  }

  /// Java's `File.canonicalPath`: symbolic links resolved in the part of the path that exists, the
  /// rest appended as written.
  static func canonicalPath(_ url: URL) -> String {
    var existing = url.standardizedFileURL.path
    var rest: [String] = []
    while !existing.isEmpty && existing != "/" {
      if let resolved = realpath(existing, nil) {
        defer { free(resolved) }
        return ([String(cString: resolved)] + rest.reversed()).joined(separator: "/")
      }
      rest.append((existing as NSString).lastPathComponent)
      existing = (existing as NSString).deletingLastPathComponent
    }
    return "/" + rest.reversed().joined(separator: "/")
  }
}

/// The length of a regular file at `url` (symbolic links followed, as Java's `isFile`), or nil.
func regularFileLength(_ url: URL) -> Int64? {
  var info = stat()
  guard stat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
  return Int64(info.st_size)
}

func deleteFile(_ url: URL) {
  // unlink(2), as java.io.File.delete for a file: no error when there is nothing to delete.
  unlink(url.path)
}
