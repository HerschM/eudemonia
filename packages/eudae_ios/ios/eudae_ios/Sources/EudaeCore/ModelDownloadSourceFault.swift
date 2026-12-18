import Foundation

/// Whether a failed transfer says the address it came from is at fault, so the next address of the
/// file is worth trying (Round 8, decision 16); the same list as `ModelDownloadSourceFault.kt`. A full
/// disk, a missing or unwritable storage and a cancel are the same at any address, so those are never
/// the source's fault. Nor is `errorUnknown`, which Android uses for its own endings (a cancel among
/// them); it is kept out here too so both platforms decide alike.
public enum ModelDownloadSourceFault {
  static let httpClientErrorFirst = 400
  static let httpServerErrorLast = 599

  /// `reason` is the reason of a failed row: a `DownloadCodes.error*` code or an HTTP status.
  public static func isSourceFault(_ reason: Int) -> Bool {
    switch reason {
    case DownloadCodes.errorHttpDataError, DownloadCodes.errorUnhandledHttpCode, DownloadCodes.errorTooManyRedirects,
      DownloadCodes.errorCannotResume:
      return true
    case httpClientErrorFirst...httpServerErrorLast:
      return true
    default:
      return false
    }
  }
}
