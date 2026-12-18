import EudaeCore
import UIKit

/// The iOS counterpart of `VibratorCaptureHaptics`: one firm tap to start, a double "success" tap to
/// stop, fired natively for every trigger. UIKit feedback generators need the main thread, so the
/// session's queue hands the haptic to it at once.
final class FeedbackCaptureHaptics: CaptureHaptics {
  func onCaptureStarted() {
    DispatchQueue.main.async {
      UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
  }

  func onCaptureStopped() {
    DispatchQueue.main.async {
      UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
  }
}
