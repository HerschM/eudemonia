import EudaeCore
import Foundation

/// The process-wide capture core of the iOS app, independent of any Flutter engine, so that a later
/// App Intent, control or widget can start and stop a recording without the app's screen.
public enum EudaeCapture {
  /// Built on first use (the plugin's registration touches it); stale parts of a recording cut off by
  /// the end of the process are salvaged before anything else runs on the core's queue.
  public static let shared: CaptureCore = makeCore()

  /// `Application Support/capture_inbox`: the folder name of the Android inbox, kept out of backups.
  public static var inboxDirectory: URL {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return support.appendingPathComponent("capture_inbox", isDirectory: true)
  }

  private static func makeCore() -> CaptureCore {
    let recorder = AVAudioEngineRecorder()
    let audioSession = RecordingAudioSession()
    let core = CaptureCore.make(
      inbox: CaptureInbox(directory: inboxDirectory, excludedFromBackup: true),
      audio: recorder,
      haptics: FeedbackCaptureHaptics(),
      audioFocus: audioSession
    )
    // Both end the recording through the same path as a user stop; a stop while idle does nothing.
    recorder.onUnexpectedStop = { [weak core] in core?.stop() }
    audioSession.onInterruption = { [weak core] in core?.stop() }
    return core
  }
}
