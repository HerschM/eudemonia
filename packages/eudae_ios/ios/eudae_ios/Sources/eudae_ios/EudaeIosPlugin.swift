import EudaeCore
import Flutter
import Foundation

/// Registers the iOS side of the `capture` and `audio_playback` channels for one Flutter engine. The
/// capture core itself (`EudaeCapture.shared`) belongs to the process, not to the engine: it is created
/// on the first registration (salvaging stale parts, as Android does when its core starts) and outlives
/// every engine.
public final class EudaeIosPlugin: NSObject, FlutterPlugin {
  private let capture: CaptureChannelHandler
  private let playback: AudioPlaybackChannelHandler

  private init(capture: CaptureChannelHandler, playback: AudioPlaybackChannelHandler) {
    self.capture = capture
    self.playback = playback
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let core = EudaeCapture.shared
    let plugin = EudaeIosPlugin(
      capture: CaptureChannelHandler(messenger: messenger, core: core),
      playback: AudioPlaybackChannelHandler(messenger: messenger, core: core)
    )
    // Published so that the engine keeps the plugin and calls detachFromEngine(for:) when it goes.
    registrar.publish(plugin)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    capture.detach()
    playback.detach()
  }
}
