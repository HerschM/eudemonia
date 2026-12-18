import Foundation
import UIKit

/// Holds a `UIApplication` background task while a model transfer moves data, so a brief trip out of
/// the app does not cut it at once. When iOS ends that time, `onExpired` runs (the transfers pause as
/// waiting to retry) and the task is ended, as iOS requires. Main queue only.
final class DownloadBackgroundTime {
  var onExpired: (() -> Void)?
  private var task: UIBackgroundTaskIdentifier = .invalid

  func setActive(_ active: Bool) {
    if active {
      guard task == .invalid else { return }
      task = UIApplication.shared.beginBackgroundTask(withName: "Eudae model download") { [weak self] in
        self?.expire()
      }
    } else {
      end()
    }
  }

  private func expire() {
    onExpired?()
    end()
  }

  private func end() {
    guard task != .invalid else { return }
    UIApplication.shared.endBackgroundTask(task)
    task = .invalid
  }
}
