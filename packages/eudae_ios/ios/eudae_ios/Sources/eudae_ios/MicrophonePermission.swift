import AVFoundation

/// The record permission, through `AVAudioApplication` from iOS 17 and `AVAudioSession` before.
enum MicrophonePermission {
  enum Status {
    case granted
    case denied
    case undetermined
  }

  static var status: Status {
    if #available(iOS 17.0, *) {
      switch AVAudioApplication.shared.recordPermission {
      case .granted: return .granted
      case .denied: return .denied
      default: return .undetermined
      }
    }
    switch AVAudioSession.sharedInstance().recordPermission {
    case .granted: return .granted
    case .denied: return .denied
    default: return .undetermined
    }
  }

  /// Shows the system's question; `completion` runs on the main queue.
  static func request(_ completion: @escaping (Bool) -> Void) {
    let deliver: (Bool) -> Void = { granted in DispatchQueue.main.async { completion(granted) } }
    if #available(iOS 17.0, *) {
      AVAudioApplication.requestRecordPermission(completionHandler: deliver)
    } else {
      AVAudioSession.sharedInstance().requestRecordPermission(deliver)
    }
  }
}
