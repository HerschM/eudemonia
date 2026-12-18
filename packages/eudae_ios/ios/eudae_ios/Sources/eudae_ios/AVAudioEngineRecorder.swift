import AVFoundation
import EudaeCore
import Foundation

/// `CaptureRecording` on `AVAudioEngine`: the microphone's input converted to the WAV format of
/// `WavFileWriter` (16 kHz mono PCM16) and written to the part file as it arrives, never held whole in
/// memory. The iOS counterpart of `CaptureRecorder.kt`.
///
/// When the engine's configuration changes (a headset plugged in or out, another app taking the
/// hardware) or the input format no longer matches the converter, the engine has stopped delivering:
/// `onUnexpectedStop` is called once, so the core stops and saves what exists through a normal stop.
final class AVAudioEngineRecorder: CaptureRecording {
  /// Called at most once per recording, on an arbitrary thread.
  var onUnexpectedStop: (() -> Void)?

  private static let wavFormat = AVAudioFormat(
    commonFormat: .pcmFormatInt16,
    sampleRate: Double(WavFileWriter.sampleRate),
    channels: AVAudioChannelCount(WavFileWriter.channels),
    interleaved: true
  )

  /// Guards everything below against the tap thread.
  private let lock = NSLock()
  private var engine: AVAudioEngine?
  private var writer: WavFileWriter?
  private var converter: AVAudioConverter?
  private var running = false
  private var unexpectedStopSignalled = false
  private var configurationObserver: NSObjectProtocol?

  /// Writes leave the tap thread at once; `stop()` waits for the queue to drain before finishing the file.
  private let writeQueue = DispatchQueue(label: "org.hashilabs.eudaemonia.capture-writer", qos: .userInitiated)

  func start(target: URL) -> Bool {
    lock.lock()
    let busy = engine != nil
    lock.unlock()
    if busy { return false }

    let newEngine = AVAudioEngine()
    let input = newEngine.inputNode
    let inputFormat = input.outputFormat(forBus: 0)
    guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
      NSLog("AVAudioEngineRecorder: no microphone input (format \(inputFormat))")
      return false
    }
    guard let wavFormat = Self.wavFormat, let newConverter = AVAudioConverter(from: inputFormat, to: wavFormat) else {
      NSLog("AVAudioEngineRecorder: unable to convert \(inputFormat) to the WAV format")
      return false
    }
    let newWriter: WavFileWriter
    do {
      newWriter = try WavFileWriter(url: target)
    } catch {
      NSLog("AVAudioEngineRecorder: unable to open \(target.path): \(error.localizedDescription)")
      return false
    }

    lock.lock()
    engine = newEngine
    writer = newWriter
    converter = newConverter
    running = true
    unexpectedStopSignalled = false
    lock.unlock()

    // About 100 ms per buffer, as the Android read loop wakes ten times a second.
    let bufferSize = AVAudioFrameCount(max(inputFormat.sampleRate / 10, 1024))
    input.installTap(onBus: 0, bufferSize: bufferSize, format: inputFormat) { [weak self] buffer, _ in
      self?.receive(buffer)
    }
    configurationObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange,
      object: newEngine,
      queue: nil
    ) { [weak self] _ in
      self?.signalUnexpectedStop("the audio engine's configuration changed")
    }

    newEngine.prepare()
    do {
      try newEngine.start()
      return true
    } catch {
      NSLog("AVAudioEngineRecorder: unable to start recording: \(error.localizedDescription)")
      input.removeTap(onBus: 0)
      removeConfigurationObserver()
      lock.lock()
      running = false
      engine = nil
      writer = nil
      converter = nil
      lock.unlock()
      newWriter.close()
      return false
    }
  }

  func stop() -> Int64 {
    lock.lock()
    guard let activeEngine = engine else {
      lock.unlock()
      return 0
    }
    let activeWriter = writer
    running = false
    lock.unlock()

    activeEngine.inputNode.removeTap(onBus: 0)
    activeEngine.stop()
    removeConfigurationObserver()
    // Every buffer the tap handed over is on the file before the header is patched.
    writeQueue.sync {}

    var dataBytes: Int64 = 0
    if let activeWriter {
      do {
        dataBytes = try activeWriter.finish()
      } catch {
        NSLog("AVAudioEngineRecorder: unable to finish the WAV file: \(error.localizedDescription)")
        dataBytes = activeWriter.dataBytes
      }
    }

    lock.lock()
    engine = nil
    writer = nil
    converter = nil
    lock.unlock()
    return WavFileWriter.durationMs(forDataBytes: dataBytes)
  }

  /// On the engine's tap thread.
  private func receive(_ buffer: AVAudioPCMBuffer) {
    lock.lock()
    guard running, let activeConverter = converter, let activeWriter = writer else {
      lock.unlock()
      return
    }
    guard buffer.format == activeConverter.inputFormat else {
      lock.unlock()
      signalUnexpectedStop("the input format changed to \(buffer.format)")
      return
    }
    let converted = Self.convert(buffer, with: activeConverter)
    lock.unlock()

    switch converted {
    case .some(let data) where !data.isEmpty:
      writeQueue.async {
        do {
          try activeWriter.write(data)
        } catch {
          NSLog("AVAudioEngineRecorder: unable to write audio: \(error.localizedDescription)")
        }
      }
    case .some:
      break
    case .none:
      signalUnexpectedStop("the audio conversion failed")
    }
  }

  /// The PCM16 bytes of `buffer` at 16 kHz mono; nil when the converter fails. The converter keeps its
  /// resampling state between buffers, so it is given one buffer at a time and told no more is ready.
  private static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter) -> Data? {
    let ratio = converter.outputFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
    guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return nil }
    var supplied = false
    var conversionError: NSError?
    let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
      if supplied {
        inputStatus.pointee = .noDataNow
        return nil
      }
      supplied = true
      inputStatus.pointee = .haveData
      return buffer
    }
    if status == .error {
      NSLog("AVAudioEngineRecorder: conversion failed: \(conversionError?.localizedDescription ?? "unknown")")
      return nil
    }
    guard output.frameLength > 0, let samples = output.int16ChannelData else { return Data() }
    return Data(bytes: samples[0], count: Int(output.frameLength) * WavFileWriter.blockAlign)
  }

  private func signalUnexpectedStop(_ reason: String) {
    lock.lock()
    let shouldSignal = running && !unexpectedStopSignalled
    if shouldSignal { unexpectedStopSignalled = true }
    lock.unlock()
    guard shouldSignal else { return }
    NSLog("AVAudioEngineRecorder: recording interrupted (\(reason)); stopping and saving it")
    onUnexpectedStop?()
  }

  private func removeConfigurationObserver() {
    if let observer = configurationObserver {
      NotificationCenter.default.removeObserver(observer)
      configurationObserver = nil
    }
  }
}
