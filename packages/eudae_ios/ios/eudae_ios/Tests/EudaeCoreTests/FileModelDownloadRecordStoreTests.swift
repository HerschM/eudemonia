// iOS only: the file that keeps the download records (Android's preferences file
// `eudaemonia_model_downloads`) and the exact text of a record, which must be Kotlin's.
import Foundation
import XCTest

@testable import EudaeCore

final class FileModelDownloadRecordStoreTests: XCTestCase {
  private var tmp: TemporaryFolder!
  private var file: URL!
  private let sha = String(repeating: "ab", count: 32)

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
    file = tmp.root.appendingPathComponent("state/\(FileModelDownloadRecordStore.fileName)")
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  func testARecordIsTheSameTextAsKotlinWrites() {
    let record = ModelDownloadRecord(
      relativePath: "qwen3-4b.gguf", downloadId: 7, sha256: sha, sizeBytes: 5,
      urls: ["https://a.example/f?x=1,2|3&y=%7C", "https://b.example/\u{00e9} f~*"], urlIndex: 1,
      title: "T\u{00ef}tle | with, separators", wifiOnly: false)

    // What java.net.URLEncoder.encode(text, "UTF-8") gives for the title and each address.
    XCTAssertEqual(
      "7|\(sha)|5|1|0|T%C3%AFtle+%7C+with%2C+separators|"
        + "https%3A%2F%2Fa.example%2Ff%3Fx%3D1%2C2%7C3%26y%3D%257C,https%3A%2F%2Fb.example%2F%C3%A9+f%7E*",
      record.encode())
  }

  func testABrokenEscapeIsAMalformedRecord() {
    XCTAssertNil(ModelDownloadRecord.decode("a", "1|\(sha)|5|0|1|bad%2|"))
    XCTAssertNil(ModelDownloadRecord.decode("a", "1|\(sha)|5|0|1|title|https%3A%ZZ"))
  }

  func testRecordsSurviveANewStoreOnTheSameFile() {
    let record = ModelDownloadRecord(
      relativePath: "parakeet-v2/encoder.int8.onnx", downloadId: 3, sha256: sha, sizeBytes: 652_282_309,
      urls: ["https://first.example/e", "https://second.example/e"], urlIndex: 1, title: "Speech model", wifiOnly: true)
    FileModelDownloadRecordStore(file: file).put(record)

    let reopened = FileModelDownloadRecordStore(file: file)

    XCTAssertEqual(record, reopened.get(record.relativePath))
    XCTAssertEqual([record], reopened.all())
  }

  func testRemoveAndAllSkipWhatCannotBeRead() throws {
    let store = FileModelDownloadRecordStore(file: file)
    store.put(ModelDownloadRecord(relativePath: "a.gguf", downloadId: 1, sha256: sha, sizeBytes: 1))
    store.put(ModelDownloadRecord(relativePath: "b.gguf", downloadId: 2, sha256: sha, sizeBytes: 2))
    // A value that is not a record, as a damaged preferences entry would be.
    var entries = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as! [String: String]
    entries["c.gguf"] = "garbage"
    try PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0).write(to: file)

    store.remove("a.gguf")

    XCTAssertNil(store.get("a.gguf"))
    XCTAssertNil(store.get("c.gguf"))
    XCTAssertEqual(["b.gguf"], store.all().map(\.relativePath))
  }

  func testAMissingFileIsAnEmptyStore() {
    let store = FileModelDownloadRecordStore(file: file)

    XCTAssertNil(store.get("a.gguf"))
    XCTAssertTrue(store.all().isEmpty)
    store.remove("a.gguf")
    XCTAssertFalse(fileExists(file))
  }
}
