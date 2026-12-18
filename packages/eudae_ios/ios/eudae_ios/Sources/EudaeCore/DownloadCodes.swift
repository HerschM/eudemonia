import Foundation

/// The status and reason codes of one model file transfer: the values of Android's `DownloadManager`
/// (`STATUS_*`, `PAUSED_*`, `ERROR_*`), so a row means the same on both platforms and the Kotlin tests
/// port with their own numbers. An HTTP failure is reported as the bare status code, as on Android.
public enum DownloadCodes {
  public static let statusPending = 1
  public static let statusRunning = 2
  public static let statusPaused = 4
  public static let statusSuccessful = 8
  public static let statusFailed = 16

  public static let pausedWaitingToRetry = 1
  public static let pausedWaitingForNetwork = 2
  public static let pausedQueuedForWifi = 3
  public static let pausedUnknown = 4

  public static let errorUnknown = 1000
  public static let errorFileError = 1001
  public static let errorUnhandledHttpCode = 1002
  public static let errorHttpDataError = 1004
  public static let errorTooManyRedirects = 1005
  public static let errorInsufficientSpace = 1006
  public static let errorDeviceNotFound = 1007
  public static let errorCannotResume = 1008
  public static let errorFileAlreadyExists = 1009
}
