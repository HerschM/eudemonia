import Foundation

/// Streams 16 kHz mono PCM16 audio into a WAV file; byte for byte what `WavFileWriter.kt` writes on Android.
///
/// The 44-byte header is written first with zero sizes and patched by `finish()`, so a file
/// left behind by a killed process holds valid PCM and can be fixed with `repairHeader(_:)`.
/// Not thread-safe: one thread writes, and `finish()` runs after that thread has stopped.
public final class WavFileWriter {
  public static let sampleRate = 16000
  public static let channels = 1
  public static let bitsPerSample = 16
  public static let headerBytes = 44
  public static let blockAlign = channels * bitsPerSample / 8
  public static let byteRate = sampleRate * blockAlign

  public static func durationMs(forDataBytes dataBytes: Int64) -> Int64 {
    dataBytes * 1000 / Int64(byteRate)
  }

  /// Rewrites the header of `file` from its length, dropping a trailing half sample.
  /// Returns false when the file is too short to hold a header.
  public static func repairHeader(_ file: URL) throws -> Bool {
    let length = fileLength(file)
    if length < Int64(headerBytes) { return false }
    let dataBytes = (length - Int64(headerBytes)) / Int64(blockAlign) * Int64(blockAlign)
    let handle = try FileHandle(forUpdating: file)
    defer { try? handle.close() }
    try handle.truncate(atOffset: UInt64(Int64(headerBytes) + dataBytes))
    try handle.seek(toOffset: 0)
    try handle.write(contentsOf: header(dataBytes: dataBytes))
    return true
  }

  /// The length of `file` in bytes; 0 when it is missing, as `java.io.File.length()` answers.
  static func fileLength(_ file: URL) -> Int64 {
    let size = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber
    return size?.int64Value ?? 0
  }

  static func header(dataBytes: Int64) -> Data {
    var bytes = [UInt8](repeating: 0, count: headerBytes)
    func ascii(_ offset: Int, _ tag: String) {
      for (i, c) in tag.utf8.enumerated() { bytes[offset + i] = c }
    }
    func int32(_ offset: Int, _ value: Int64) {
      for i in 0..<4 { bytes[offset + i] = UInt8(truncatingIfNeeded: value >> (8 * i)) }
    }
    func int16(_ offset: Int, _ value: Int) {
      bytes[offset] = UInt8(truncatingIfNeeded: value)
      bytes[offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
    }
    ascii(0, "RIFF")
    int32(4, 36 + dataBytes)
    ascii(8, "WAVE")
    ascii(12, "fmt ")
    int32(16, 16)
    int16(20, 1)  // PCM
    int16(22, channels)
    int32(24, Int64(sampleRate))
    int32(28, Int64(byteRate))
    int16(32, blockAlign)
    int16(34, bitsPerSample)
    ascii(36, "data")
    int32(40, dataBytes)
    return Data(bytes)
  }

  private let handle: FileHandle

  public private(set) var dataBytes: Int64 = 0

  /// Creates or empties `url` and writes the placeholder header.
  public init(url: URL) throws {
    if !FileManager.default.fileExists(atPath: url.path) {
      guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
        throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
      }
    }
    handle = try FileHandle(forUpdating: url)
    do {
      try handle.truncate(atOffset: 0)
      try handle.write(contentsOf: WavFileWriter.header(dataBytes: 0))
    } catch {
      try? handle.close()
      throw error
    }
  }

  public func write(_ data: Data) throws {
    try handle.write(contentsOf: data)
    dataBytes += Int64(data.count)
  }

  /// Patches the header sizes, closes the file and returns the number of PCM bytes.
  public func finish() throws -> Int64 {
    defer { try? handle.close() }
    try handle.seek(toOffset: 0)
    try handle.write(contentsOf: WavFileWriter.header(dataBytes: dataBytes))
    return dataBytes
  }

  /// Closes the file without patching the header (for a recording that failed to start).
  public func close() {
    try? handle.close()
  }
}
