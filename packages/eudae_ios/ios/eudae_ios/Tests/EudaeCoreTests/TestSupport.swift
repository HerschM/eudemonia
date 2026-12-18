// Shared helpers of the EudaeCore tests: the counterpart of JUnit's TemporaryFolder and of the
// little-endian ByteBuffer reads in the Kotlin tests.
import Foundation
import XCTest

/// A fresh folder per test, removed again afterwards (JUnit's `TemporaryFolder`).
final class TemporaryFolder {
  let root: URL

  init() {
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EudaeCoreTests-\(UUID().uuidString)", isDirectory: true)
    try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  /// An empty file in the folder (JUnit's `newFile`).
  func newFile(_ name: String) -> URL {
    let file = root.appendingPathComponent(name)
    FileManager.default.createFile(atPath: file.path, contents: Data())
    return file
  }

  func delete() {
    try? FileManager.default.removeItem(at: root)
  }
}

func fileBytes(_ url: URL) -> Data {
  (try? Data(contentsOf: url)) ?? Data()
}

func fileLength(_ url: URL) -> Int64 {
  let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber
  return size?.int64Value ?? 0
}

func fileExists(_ url: URL) -> Bool {
  FileManager.default.fileExists(atPath: url.path)
}

func writeBytes(_ url: URL, _ bytes: [UInt8]) {
  try! Data(bytes).write(to: url)
}

func appendBytes(_ url: URL, _ bytes: [UInt8]) {
  let handle = try! FileHandle(forWritingTo: url)
  try! handle.seekToEnd()
  try! handle.write(contentsOf: Data(bytes))
  try! handle.close()
}

/// Little-endian reads from the start of a file, like `ByteBuffer.order(LITTLE_ENDIAN)`.
struct LittleEndianHeader {
  let data: Data

  init(_ url: URL) {
    data = fileBytes(url)
  }

  func int32(_ offset: Int) -> Int32 {
    let bytes = [UInt8](data[data.startIndex + offset..<data.startIndex + offset + 4])
    return Int32(bitPattern: UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24)
  }

  func int16(_ offset: Int) -> Int16 {
    let bytes = [UInt8](data[data.startIndex + offset..<data.startIndex + offset + 2])
    return Int16(bitPattern: UInt16(bytes[0]) | UInt16(bytes[1]) << 8)
  }

  func tag(_ offset: Int) -> String {
    String(decoding: data[data.startIndex + offset..<data.startIndex + offset + 4], as: UTF8.self)
  }
}
