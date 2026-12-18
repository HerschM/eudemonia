import Foundation

/// Message shapes of the `org.hashilabs.eudaemonia/capture` method channel; the same names and keys
/// as `CaptureChannelCodec.kt`. A missing value is `NSNull`, which the Flutter codec sends as null.
public enum CaptureChannelCodec {
  public static let channelName = "org.hashilabs.eudaemonia/capture"

  public static let methodOnStateChanged = "onStateChanged"
  public static let methodOnCaptureSaved = "onCaptureSaved"

  /// Android only: a note typed in its compose window waits in the written-note inbox. Never sent on iOS.
  public static let methodOnWrittenNoteSaved = "onWrittenNoteSaved"

  /// Dart tells how many thoughts the open app will still process itself (Android's notification uses it).
  public static let methodSetWaitingForAppCount = "setWaitingForAppCount"

  /// Dart asks how many thoughts had waited for the app when this engine attached; answers an int.
  public static let methodWaitedWithoutApp = "waitedWithoutApp"

  /// Every state carries the recording length limit, so Dart can show it next to its timer.
  public static func encodeState(_ state: CaptureState) -> [String: Any] {
    [
      "isRecording": state.isRecording,
      "startedAtMs": state.startedAtMs.map { $0 as Any } ?? NSNull(),
      "maxDurationMs": CaptureLimits.maxRecordingMs,
    ]
  }

  public static func encodeSaved(_ capture: SavedCapture) -> [String: Any] {
    ["path": capture.file.path, "startedAtMs": capture.startedAtMs]
  }

  public static func encodeCommitted(_ capture: CommittedCapture) -> [String: Any] {
    ["path": capture.file.path, "startedAtMs": capture.startedAtMs]
  }
}
