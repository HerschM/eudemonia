import EudaeCore
import Flutter
import Foundation

/// Registers the iOS side of the `capture`, `audio_playback` and `model_files` channels for one Flutter
/// engine. The capture core (`EudaeCapture.shared`) and the model file service (`EudaeModelFiles.shared`)
/// belong to the process, not to the engine: each is created on the first registration (the capture core
/// salvaging stale parts, as Android does when its core starts; the model files resuming transfers cut
/// off by the end of the process) and outlives every engine.
public final class EudaeIosPlugin: NSObject, FlutterPlugin {
  private let capture: CaptureChannelHandler
  private let playback: AudioPlaybackChannelHandler
  private let modelFiles: ModelFilesChannelHandler

  private init(capture: CaptureChannelHandler, playback: AudioPlaybackChannelHandler, modelFiles: ModelFilesChannelHandler) {
    self.capture = capture
    self.playback = playback
    self.modelFiles = modelFiles
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let core = EudaeCapture.shared
    let plugin = EudaeIosPlugin(
      capture: CaptureChannelHandler(messenger: messenger, core: core),
      playback: AudioPlaybackChannelHandler(messenger: messenger, core: core),
      modelFiles: ModelFilesChannelHandler(messenger: messenger, service: EudaeModelFiles.shared)
    )
    // Published so that the engine keeps the plugin and calls detachFromEngine(for:) when it goes.
    registrar.publish(plugin)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    capture.detach()
    playback.detach()
    modelFiles.detach()
  }
}
