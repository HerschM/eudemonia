import Foundation

/// Why one attempt of a transfer stopped short; the internal statuses of Android's `DownloadThread`.
public enum ModelTransferStop: Error, Equatable {
  /// An HTTP status of 400 to 599, reported as the bare code.
  case http(Int)
  case unhandledHttpCode
  /// The connection broke, the body ended early, or the request could not be made.
  case httpDataError
  case tooManyRedirects
  case cannotResume
  case insufficientSpace
  case fileError

  /// The `DownloadCodes` reason a failed row carries.
  public var reason: Int {
    switch self {
    case .http(let code): return code
    case .unhandledHttpCode: return DownloadCodes.errorUnhandledHttpCode
    case .httpDataError: return DownloadCodes.errorHttpDataError
    case .tooManyRedirects: return DownloadCodes.errorTooManyRedirects
    case .cannotResume: return DownloadCodes.errorCannotResume
    case .insufficientSpace: return DownloadCodes.errorInsufficientSpace
    case .fileError: return DownloadCodes.errorFileError
    }
  }

  /// Tried again by itself (`DownloadThread.isStatusRetryable`): a broken connection, 500 and 503.
  public var isRetryable: Bool {
    switch self {
    case .httpDataError, .http(500), .http(503): return true
    default: return false
    }
  }
}

/// What to do with one HTTP response of a transfer.
public enum ModelTransferResponseAction: Equatable {
  /// Take the body: from the start (200) or from where the part file ends (206).
  case body(partial: Bool)
  case redirect
  case stop(ModelTransferStop)
}

/// The HTTP rules of a model transfer, as Android's `DownloadThread` applies them, so a server is
/// treated alike on both platforms.
public enum ModelTransferPolicy {
  /// Requests per attempt, the redirects followed included (`Constants.MAX_REDIRECTS`).
  public static let maxRequestsPerAttempt = 5
  /// Attempts in a row without progress before a retryable stop becomes a failure (`MAX_RETRIES`).
  public static let maxRetries = 5
  public static let retryFirstDelayMs: Int64 = 30_000
  public static let minRetryAfterSeconds: Int64 = 30
  public static let maxRetryAfterSeconds: Int64 = 24 * 60 * 60

  /// The headers of one request: never compressed (the length must be the file's), and when resuming
  /// the rest of the file from `offset`, only if it is still the same file (`If-Match` on its ETag).
  public static func requestHeaders(offset: Int64, etag: String?) -> [String: String] {
    var headers = ["Accept-Encoding": "identity"]
    if offset > 0 {
      if let etag { headers["If-Match"] = etag }
      headers["Range"] = "bytes=\(offset)-"
    }
    return headers
  }

  public static func classify(statusCode: Int, resuming: Bool) -> ModelTransferResponseAction {
    switch statusCode {
    // A server that ignores Range sends the whole file again: Android gives up rather than append it.
    case 200: return resuming ? .stop(.cannotResume) : .body(partial: false)
    case 206: return resuming ? .body(partial: true) : .stop(.cannotResume)
    case 301, 302, 303, 307: return .redirect
    case 412, 416: return .stop(.cannotResume)
    case 400...599: return .stop(.http(statusCode))
    default: return .stop(.unhandledHttpCode)
    }
  }

  /// The address a redirect leads to, or the stop it ends in: an unreadable `Location` is a broken
  /// request, and a plain `http` target is refused as Android refuses cleartext traffic (HTTP 400).
  public static func redirectTarget(location: String?, from current: URL) -> Result<URL, ModelTransferStop> {
    guard let location, let target = URL(string: location, relativeTo: current)?.absoluteURL,
      let scheme = target.scheme?.lowercased()
    else { return .failure(.httpDataError) }
    if scheme == "https" { return .success(target) }
    if scheme == "http" { return .failure(.http(400)) }
    return .failure(.httpDataError)
  }

  /// How long a paused transfer waits before its next attempt (`DownloadInfo.restartTime`): a
  /// server's `Retry-After` when it gave one, otherwise 30 s doubled per failure, with up to one
  /// more delay of random spread (`fuzz` in 0..<1000).
  public static func retryDelayMs(numFailed: Int, retryAfterSeconds: Int64?, fuzz: Int) -> Int64 {
    if let retryAfterSeconds, retryAfterSeconds > 0 { return retryAfterSeconds * 1000 }
    let factor = Int64(1) << Int64(max(numFailed - 1, 0))
    return retryFirstDelayMs * Int64(1000 + fuzz) / 1000 * factor
  }

  /// A 503's `Retry-After` in whole seconds, clamped to 30 s ... 24 h plus a random 0 ... 30 s
  /// (`spread`), as `DownloadThread.parseUnavailableHeaders`; nil when absent or not a number.
  public static func retryAfterSeconds(header: String?, spread: Int64) -> Int64? {
    guard let header, let seconds = Int64(header.trimmingCharacters(in: .whitespaces)), seconds >= 0 else {
      return nil
    }
    return min(max(seconds, minRetryAfterSeconds), maxRetryAfterSeconds) + spread
  }
}
