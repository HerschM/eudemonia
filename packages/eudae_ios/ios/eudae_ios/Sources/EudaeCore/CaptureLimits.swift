import Foundation

/// How long one recording may run; the same values as `CaptureLimits.kt`, which Dart also reads.
public enum CaptureLimits {
  /// A recording stops and is saved, exactly like a user stop, when it reaches this length.
  public static let maxRecordingMs: Int64 = 5 * 60 * 1000

  /// Chronometer format of a running recording, e.g. `Recording 1:30 / 5:00` (`%s` is the elapsed time).
  public static let recordingChronometerFormat = "Recording %s / \(formatMinutesSeconds(maxRecordingMs))"

  /// `m:ss`, the way a chronometer shows a time under an hour.
  public static func formatMinutesSeconds(_ ms: Int64) -> String {
    let totalSeconds = max(ms, 0) / 1000
    let seconds = totalSeconds % 60
    return "\(totalSeconds / 60):\(seconds < 10 ? "0" : "")\(seconds)"
  }
}

/// Runs a task once after a delay, independently of Flutter; the returned handle cancels it.
public protocol CaptureLimitTimer: AnyObject {
  func schedule(delayMs: Int64, task: @escaping () -> Void) -> CaptureLimitTimerHandle
}

public struct CaptureLimitTimerHandle {
  private let onCancel: () -> Void

  public init(_ onCancel: @escaping () -> Void) {
    self.onCancel = onCancel
  }

  public func cancel() {
    onCancel()
  }
}

/// `CaptureLimitTimer` on a dispatch queue (the session's own), timed on the wall clock so that
/// time asleep counts.
public final class DispatchCaptureLimitTimer: CaptureLimitTimer {
  private let queue: DispatchQueue

  public init(queue: DispatchQueue) {
    self.queue = queue
  }

  public func schedule(delayMs: Int64, task: @escaping () -> Void) -> CaptureLimitTimerHandle {
    let item = DispatchWorkItem(block: task)
    queue.asyncAfter(wallDeadline: .now() + .milliseconds(Int(delayMs)), execute: item)
    return CaptureLimitTimerHandle { item.cancel() }
  }
}
