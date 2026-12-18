import EudaeCore
import Flutter
import Foundation

/// `org.hashilabs.eudaemonia/capture` on iOS: the same messages as `MainActivity.handleCaptureCall`.
/// Dart starts and stops captures and lists the inbox; native pushes every state change and saved file,
/// whatever triggered it, while this engine is attached. With no engine nothing is sent and finished
/// files wait in the inbox.
///
/// The Android-only methods are answered with what the Dart side already reads as "not available here":
/// no widget pinning, no Quick Settings tile, no capture notification to count for.
final class CaptureChannelHandler {
  private let channel: FlutterMethodChannel
  private let core: CaptureControl
  private let listener: ChannelCaptureListener

  init(messenger: FlutterBinaryMessenger, core: CaptureControl) {
    channel = FlutterMethodChannel(name: CaptureChannelCodec.channelName, binaryMessenger: messenger)
    self.core = core
    listener = ChannelCaptureListener(channel: channel)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result: result)
    }
    core.addListener(listener)
  }

  func detach() {
    core.removeListener(listener)
    channel.setMethodCallHandler(nil)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getState":
      result(CaptureChannelCodec.encodeState(core.state))
    case "start":
      // As on Android: without the microphone permission the system is asked and the answer is idle;
      // the user starts again once it is granted.
      switch MicrophonePermission.status {
      case .granted:
        core.start { state in result(CaptureChannelCodec.encodeState(state)) }
      case .undetermined:
        MicrophonePermission.request { _ in }
        result(CaptureChannelCodec.encodeState(.idle))
      case .denied:
        result(CaptureChannelCodec.encodeState(.idle))
      }
    // The saved file is not returned here; it always arrives through onCaptureSaved.
    case "stop":
      core.stop { state in result(CaptureChannelCodec.encodeState(state)) }
    case "listPendingCaptures":
      core.listCommitted { committed in result(committed.map(CaptureChannelCodec.encodeCommitted)) }
    // Android's capture notification shows this count while no engine is attached; iOS has no such line.
    case CaptureChannelCodec.methodSetWaitingForAppCount:
      result(nil)
    // Nothing waits for the app outside it on iOS (yet): Dart reads 0 as "nothing had waited".
    case CaptureChannelCodec.methodWaitedWithoutApp:
      result(0)
    // Dart: `?? false`, "pinning is unsupported".
    case "requestPinWidget":
      result(false)
    // Dart: a name of TileAddResult; `unavailable` is what it uses for "no tile on this system".
    case "requestAddTile":
      result("unavailable")
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Forwards the core's events to Dart; the core calls it on the main queue.
private final class ChannelCaptureListener: CaptureListener {
  private weak var channel: FlutterMethodChannel?

  init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  func onStateChanged(_ state: CaptureState) {
    channel?.invokeMethod(CaptureChannelCodec.methodOnStateChanged, arguments: CaptureChannelCodec.encodeState(state))
  }

  func onCaptureSaved(_ capture: SavedCapture) {
    channel?.invokeMethod(CaptureChannelCodec.methodOnCaptureSaved, arguments: CaptureChannelCodec.encodeSaved(capture))
  }
}
