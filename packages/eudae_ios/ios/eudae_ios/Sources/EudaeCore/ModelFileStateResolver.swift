import Foundation

/// One transfer row as the model file logic sees it; `status` and `reason` are `DownloadCodes`.
public struct DownloadRow: Equatable {
  public let status: Int
  public let reason: Int
  public let bytesSoFar: Int64
  /// -1 until the server has announced the length.
  public let totalBytes: Int64
  /// Where the transport says it wrote the file, when it says so.
  public let localPath: String?

  public init(status: Int, reason: Int, bytesSoFar: Int64, totalBytes: Int64, localPath: String?) {
    self.status = status
    self.reason = reason
    self.bytesSoFar = bytesSoFar
    self.totalBytes = totalBytes
    self.localPath = localPath
  }
}

/// Everything known about one model file at the moment its state is asked for.
public struct ModelFileFacts: Equatable {
  public let relativePath: String
  public let expectedSizeBytes: Int64
  /// Length of the file at its final path, or nil when there is none.
  public let finalLength: Int64?
  public let hasRecord: Bool
  /// The record's transfer row, or nil when the transport no longer knows the id.
  public let row: DownloadRow?
  public let verifying: Bool
  public let rememberedFailure: String?

  public init(
    relativePath: String, expectedSizeBytes: Int64, finalLength: Int64?, hasRecord: Bool, row: DownloadRow?,
    verifying: Bool, rememberedFailure: String?
  ) {
    self.relativePath = relativePath
    self.expectedSizeBytes = expectedSizeBytes
    self.finalLength = finalLength
    self.hasRecord = hasRecord
    self.row = row
    self.verifying = verifying
    self.rememberedFailure = rememberedFailure
  }
}

/// The state of one model file as sent to Dart on `org.hashilabs.eudaemonia/model_files`.
public struct ModelFileStatus: Equatable {
  public let relativePath: String
  public let state: String
  public let downloadedBytes: Int64
  public let totalBytes: Int64
  public let reason: String?

  public init(relativePath: String, state: String, downloadedBytes: Int64, totalBytes: Int64, reason: String?) {
    self.relativePath = relativePath
    self.state = state
    self.downloadedBytes = downloadedBytes
    self.totalBytes = totalBytes
    self.reason = reason
  }

  /// The same keys as `ModelFileStatus.toMap()` in Kotlin; a missing reason is `NSNull` (Dart's null).
  public func toMap() -> [String: Any] {
    [
      "relativePath": relativePath,
      "state": state,
      "downloadedBytes": downloadedBytes,
      "totalBytes": totalBytes,
      "reason": reason.map { $0 as Any } ?? NSNull(),
    ]
  }
}

/// Turns what is on disk, in the records and in the transport into one model file state; the same
/// rules as `ModelFileStateResolver.kt`.
///
/// A file only ever gets its final name after its checksum matched, so a final file of the
/// expected length is ready whatever else is known (a file copied in by a developer counts too).
public enum ModelFileStateResolver {
  public static let stateAbsent = "absent"
  public static let stateQueued = "queued"
  public static let stateRunning = "running"
  public static let statePaused = "paused"
  public static let stateVerifying = "verifying"
  public static let stateReady = "ready"
  public static let stateFailed = "failed"

  public static let reasonWaitingForWifi = "waiting_for_wifi"
  public static let reasonWaitingForNetwork = "waiting_for_network"
  public static let reasonWaitingToRetry = "waiting_to_retry"
  public static let reasonUnknown = "unknown"
  public static let reasonChecksum = "checksum"
  public static let reasonInsufficientSpace = "insufficient_space"
  public static let reasonFileError = "file_error"
  public static let reasonCancelled = "cancelled"
  public static let httpReasonPrefix = "http_"

  public static func resolve(_ facts: ModelFileFacts) -> ModelFileStatus {
    let size = facts.expectedSizeBytes
    func status(_ state: String, _ downloaded: Int64 = 0, _ total: Int64? = nil, _ reason: String? = nil) -> ModelFileStatus {
      ModelFileStatus(
        relativePath: facts.relativePath, state: state, downloadedBytes: downloaded, totalBytes: total ?? size,
        reason: reason)
    }

    if facts.finalLength == size { return status(stateReady, size) }
    if facts.verifying { return status(stateVerifying, size) }
    if facts.hasRecord {
      guard let row = facts.row else { return status(stateFailed, 0, nil, reasonCancelled) }
      let downloaded = max(row.bytesSoFar, 0)
      let total = row.totalBytes > 0 ? row.totalBytes : size
      switch row.status {
      case DownloadCodes.statusPending: return status(stateQueued, downloaded, total)
      case DownloadCodes.statusRunning: return status(stateRunning, downloaded, total)
      case DownloadCodes.statusPaused: return status(statePaused, downloaded, total, pausedReason(row.reason))
      // Transferred but not yet picked up for verification; reconcile is about to.
      case DownloadCodes.statusSuccessful: return status(stateVerifying, size)
      case DownloadCodes.statusFailed: return status(stateFailed, downloaded, total, failedReason(row.reason))
      default: return status(stateQueued, downloaded, total)
      }
    }
    if let failure = facts.rememberedFailure { return status(stateFailed, 0, nil, failure) }
    return status(stateAbsent)
  }

  static func pausedReason(_ reason: Int) -> String {
    switch reason {
    case DownloadCodes.pausedQueuedForWifi: return reasonWaitingForWifi
    case DownloadCodes.pausedWaitingForNetwork: return reasonWaitingForNetwork
    case DownloadCodes.pausedWaitingToRetry: return reasonWaitingToRetry
    default: return reasonUnknown
    }
  }

  /// The reason Dart is told for a failed row whose reason is `reason`; an HTTP failure is the bare code.
  public static func failedReason(_ reason: Int) -> String {
    switch reason {
    case 100...599: return httpReasonPrefix + String(reason)
    case DownloadCodes.errorInsufficientSpace: return reasonInsufficientSpace
    case DownloadCodes.errorFileError, DownloadCodes.errorDeviceNotFound, DownloadCodes.errorFileAlreadyExists:
      return reasonFileError
    default: return reasonUnknown
    }
  }
}
