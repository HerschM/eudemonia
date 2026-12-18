import EudaeCore
import Flutter
import Foundation

/// `org.hashilabs.eudaemonia/model_files` on iOS: the same methods, arguments and answers as
/// `ModelFilesChannel.kt`. Calls run on the service's work queue and answer on the main queue; Dart polls
/// `status` for progress and is told `onChanged` when a transfer ends or a verification finishes.
/// One handler per attached engine; the service behind it belongs to the process.
final class ModelFilesChannelHandler {
  private let channel: FlutterMethodChannel
  private let service: EudaeModelFiles

  init(messenger: FlutterBinaryMessenger, service: EudaeModelFiles) {
    channel = FlutterMethodChannel(name: ModelFilesChannelCodec.channelName, binaryMessenger: messenger)
    self.service = service
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result: result)
    }
    service.setListener(self) { [weak self] in
      self?.channel.invokeMethod(ModelFilesChannelCodec.methodOnChanged, arguments: nil)
    }
  }

  func detach() {
    service.clearListener(self)
    channel.setMethodCallHandler(nil)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let coordinator = service.coordinator
    let arguments = call.arguments
    let work: () throws -> Any?
    switch call.method {
    case ModelFilesChannelCodec.methodGetDeviceInfo:
      work = { [service] in service.deviceInfo() }
    case ModelFilesChannelCodec.methodStatus:
      work = { try coordinator.status(ModelFilesChannelCodec.decodeQueries(arguments)).map { $0.toMap() } }
    case ModelFilesChannelCodec.methodDownload:
      work = { try coordinator.download(ModelFilesChannelCodec.decodeDownload(arguments)) }
    case ModelFilesChannelCodec.methodCancel:
      work = {
        try coordinator.cancel(ModelFilesChannelCodec.decodeRelativePath(arguments))
        return nil
      }
    case ModelFilesChannelCodec.methodDelete:
      work = {
        try coordinator.delete(ModelFilesChannelCodec.decodeRelativePath(arguments))
        return nil
      }
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    let method = call.method
    service.workQueue.async {
      do {
        let value = try work()
        DispatchQueue.main.async { result(value) }
      } catch let error as ModelFilesArgumentError {
        DispatchQueue.main.async { result(FlutterError(code: "INVALID_ARGUMENT", message: error.message, details: nil)) }
      } catch {
        NSLog("ModelFilesChannel: \(method) failed: \(error.localizedDescription)")
        DispatchQueue.main.async {
          result(FlutterError(code: "MODEL_FILES_ERROR", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
