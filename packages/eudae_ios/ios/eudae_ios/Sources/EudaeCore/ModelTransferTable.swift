import Foundation

/// One transfer of the iOS transport, kept across the end of the process (Android keeps its
/// `DownloadManager` rows in the system's database). `status` and `reason` are `DownloadCodes`.
public struct ModelTransferRow: Codable, Equatable {
  public var id: Int64
  public var url: String
  public var destinationSubPath: String
  public var title: String
  public var wifiOnly: Bool
  public var status: Int
  public var reason: Int
  public var bytesSoFar: Int64
  /// -1 until the server has announced the length.
  public var totalBytes: Int64
  /// The server's ETag of the file, sent back as `If-Match` when the transfer resumes.
  public var etag: String?
  /// Attempts in a row that ended without progress.
  public var numFailed: Int
  /// When a transfer paused to retry may start again (milliseconds since 1970).
  public var retryAtMs: Int64

  public init(
    id: Int64, url: String, destinationSubPath: String, title: String, wifiOnly: Bool,
    status: Int = DownloadCodes.statusPending, reason: Int = 0, bytesSoFar: Int64 = 0, totalBytes: Int64 = -1,
    etag: String? = nil, numFailed: Int = 0, retryAtMs: Int64 = 0
  ) {
    self.id = id
    self.url = url
    self.destinationSubPath = destinationSubPath
    self.title = title
    self.wifiOnly = wifiOnly
    self.status = status
    self.reason = reason
    self.bytesSoFar = bytesSoFar
    self.totalBytes = totalBytes
    self.etag = etag
    self.numFailed = numFailed
    self.retryAtMs = retryAtMs
  }

  /// Successful or failed: nothing more happens to it until it is removed.
  public var isFinal: Bool { status == DownloadCodes.statusSuccessful || status == DownloadCodes.statusFailed }
}

/// Every transfer row and the next id to give.
public struct ModelTransferTable: Codable, Equatable {
  public var nextId: Int64
  public var rows: [ModelTransferRow]

  public init(nextId: Int64 = 1, rows: [ModelTransferRow] = []) {
    self.nextId = nextId
    self.rows = rows
  }
}

public protocol ModelTransferTableStore: AnyObject {
  func load() -> ModelTransferTable?
  func save(_ table: ModelTransferTable)
}

/// The table as one JSON file, rewritten atomically on every change of state (not on every chunk:
/// the bytes so far are taken from the part file's length when the process starts again).
public final class FileModelTransferTableStore: ModelTransferTableStore {
  public static let fileName = "model_transfers.json"

  private let file: URL

  public init(file: URL) {
    self.file = file
  }

  public func load() -> ModelTransferTable? {
    guard let data = try? Data(contentsOf: file) else { return nil }
    return try? JSONDecoder().decode(ModelTransferTable.self, from: data)
  }

  public func save(_ table: ModelTransferTable) {
    do {
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(table).write(to: file, options: .atomic)
    } catch {
      NSLog("ModelTransfers: unable to save the transfer table: \(error.localizedDescription)")
    }
  }
}
