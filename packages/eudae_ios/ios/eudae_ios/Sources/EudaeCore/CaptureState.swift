import Foundation

/// Whether a capture is being recorded, and since when (wall-clock ms).
public struct CaptureState: Equatable {
  public let isRecording: Bool
  public let startedAtMs: Int64?

  public init(isRecording: Bool, startedAtMs: Int64?) {
    self.isRecording = isRecording
    self.startedAtMs = startedAtMs
  }

  public static let idle = CaptureState(isRecording: false, startedAtMs: nil)
}

/// A recording that has been committed to the capture inbox.
public struct SavedCapture: Equatable {
  public let file: URL
  public let startedAtMs: Int64
  public let durationMs: Int64

  public init(file: URL, startedAtMs: Int64, durationMs: Int64) {
    self.file = file
    self.startedAtMs = startedAtMs
    self.durationMs = durationMs
  }
}

/// Observes the capture session. Callbacks arrive on the main queue.
public protocol CaptureListener: AnyObject {
  func onStateChanged(_ state: CaptureState)
  func onCaptureSaved(_ capture: SavedCapture)
}

extension CaptureListener {
  public func onCaptureSaved(_ capture: SavedCapture) {}
}
