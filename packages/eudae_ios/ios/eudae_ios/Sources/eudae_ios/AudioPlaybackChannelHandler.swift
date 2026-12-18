import AVFoundation
import EudaeCore
import Flutter
import Foundation

/// `org.hashilabs.eudaemonia/audio_playback` on iOS with `AVAudioPlayer`: the same methods, arguments,
/// results and error codes as `MainActivity.handleAudioCall`. `onAudioPlaybackComplete` is sent when a
/// recording ends, fails while playing, or is cut off by an interruption.
///
/// The audio session is set for playback (`.playback`, so the ring/silent switch does not mute a voice
/// note, as Android plays it regardless) while something plays, and given back on pause, stop and end.
/// While a thought is being recorded nothing is played: changing the shared session for playback would
/// end the recording, so `playAudio` answers an error, which Dart already turns into "not playing".
final class AudioPlaybackChannelHandler: NSObject, AVAudioPlayerDelegate {
  static let channelName = "org.hashilabs.eudaemonia/audio_playback"
  static let methodOnComplete = "onAudioPlaybackComplete"

  private let channel: FlutterMethodChannel
  private let core: CaptureControl
  private var player: AVAudioPlayer?
  private var currentlyPlayingPath: String?
  private var interruptionObserver: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger, core: CaptureControl) {
    channel = FlutterMethodChannel(name: AudioPlaybackChannelHandler.channelName, binaryMessenger: messenger)
    self.core = core
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result: result)
    }
    interruptionObserver = NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: nil,
      queue: .main
    ) { [weak self] note in
      let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      guard let raw, AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
      self?.interrupted()
    }
  }

  func detach() {
    channel.setMethodCallHandler(nil)
    if let observer = interruptionObserver {
      NotificationCenter.default.removeObserver(observer)
      interruptionObserver = nil
    }
    player?.stop()
    player = nil
    currentlyPlayingPath = nil
    deactivateSession()
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "playAudio":
      let path = (call.arguments as? [String: Any])?["path"] as? String
      guard let path, !path.isEmpty else {
        result(FlutterError(code: "INVALID_PATH", message: "Audio path is required", details: nil))
        return
      }
      guard FileManager.default.fileExists(atPath: path) else {
        NSLog("AudioPlayback: audio file not found at: \(path)")
        result(FlutterError(code: "FILE_NOT_FOUND", message: "Audio file does not exist at \(path)", details: nil))
        return
      }
      play(path, result: result)
    case "pauseAudio":
      if player?.isPlaying == true { player?.pause() }
      deactivateSession()
      result(true)
    case "stopAudio":
      player?.stop()
      player = nil
      currentlyPlayingPath = nil
      deactivateSession()
      result(true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func play(_ path: String, result: @escaping FlutterResult) {
    if core.state.isRecording {
      result(FlutterError(code: "PLAYBACK_ERROR", message: "A thought is being recorded", details: nil))
      return
    }
    do {
      try activateSession()
      // The same recording again resumes where it was paused.
      if let player, currentlyPlayingPath == path {
        player.play()
        result(true)
        return
      }
      player?.stop()
      player = nil

      let newPlayer = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      newPlayer.delegate = self
      newPlayer.prepareToPlay()
      guard newPlayer.play() else {
        throw NSError(domain: "AudioPlayback", code: 1, userInfo: [NSLocalizedDescriptionKey: "The player did not start"])
      }
      player = newPlayer
      currentlyPlayingPath = path
      result(true)
    } catch {
      NSLog("AudioPlayback: error playing audio file \(path): \(error.localizedDescription)")
      currentlyPlayingPath = nil
      deactivateSession()
      result(FlutterError(code: "PLAYBACK_ERROR", message: error.localizedDescription, details: nil))
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    ended(player)
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    NSLog("AudioPlayback: decode error: \(error?.localizedDescription ?? "unknown")")
    ended(player)
  }

  private func ended(_ finished: AVAudioPlayer) {
    let notify = {
      guard finished === self.player else { return }
      self.currentlyPlayingPath = nil
      self.deactivateSession()
      self.channel.invokeMethod(AudioPlaybackChannelHandler.methodOnComplete, arguments: nil)
    }
    if Thread.isMainThread { notify() } else { DispatchQueue.main.async(execute: notify) }
  }

  /// The system has paused the player; Dart is told it no longer plays, and a play of the same path resumes.
  private func interrupted() {
    guard let player, player.isPlaying || currentlyPlayingPath != nil else { return }
    player.pause()
    channel.invokeMethod(AudioPlaybackChannelHandler.methodOnComplete, arguments: nil)
  }

  private func activateSession() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playback, mode: .spokenAudio, options: [])
    try session.setActive(true)
  }

  private func deactivateSession() {
    // While a recording holds the session it is the recording's to give back.
    if core.state.isRecording { return }
    do {
      try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    } catch {
      NSLog("AudioPlayback: unable to deactivate the audio session: \(error.localizedDescription)")
    }
  }
}
