import AVFoundation
import EudaeCore
import Foundation

/// The iOS counterpart of `CaptureAudioFocus.kt`: the shared audio session is set for recording and
/// activated when a recording starts, which pauses other apps' sound, and deactivated with
/// `.notifyOthersOnDeactivation` when it stops, so they may resume.
///
/// An interruption while recording (a phone call, Siri, an alarm) or a reset of the media services
/// ends the recording: `onInterruption` asks the core to stop and save it like a user stop.
final class RecordingAudioSession: CaptureAudioFocus {
  /// Called on an arbitrary thread while a recording holds the session.
  var onInterruption: (() -> Void)?

  private let lock = NSLock()
  private var active = false
  private var observers: [NSObjectProtocol] = []

  init() {
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard let raw, AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
        self?.interrupted("an audio interruption began")
      }
    )
    observers.append(
      center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
        self?.interrupted("the media services were reset")
      }
    )
  }

  deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
  }

  func acquire() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.record, mode: .default, options: [])
      // Without this, iOS mutes the app's own haptics while the microphone records.
      try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
      try session.setActive(true)
      setActive(true)
    } catch {
      // The recorder then fails to start, and the session gives the focus back at once.
      NSLog("RecordingAudioSession: unable to activate the audio session: \(error.localizedDescription)")
    }
  }

  func release() {
    setActive(false)
    do {
      try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    } catch {
      NSLog("RecordingAudioSession: unable to deactivate the audio session: \(error.localizedDescription)")
    }
  }

  private func setActive(_ value: Bool) {
    lock.lock()
    active = value
    lock.unlock()
  }

  private func interrupted(_ reason: String) {
    lock.lock()
    let recording = active
    lock.unlock()
    guard recording else { return }
    NSLog("RecordingAudioSession: \(reason) while recording; stopping and saving it")
    onInterruption?()
  }
}
