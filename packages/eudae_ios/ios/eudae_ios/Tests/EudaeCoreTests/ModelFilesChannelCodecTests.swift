// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/ModelFilesChannelCodecTest.kt case for case.
// Values are given as the Flutter codec delivers them on iOS (NSNumber, NSNull), plus the iOS-only
// check that a boolean is not taken for a number and a number not for a boolean.
import Foundation
import XCTest

@testable import EudaeCore

final class ModelFilesChannelCodecTests: XCTestCase {
  private func assertInvalid(_ message: String = "", _ body: () throws -> Void) {
    XCTAssertThrowsError(try body(), message) { XCTAssertTrue($0 is ModelFilesArgumentError, message) }
  }

  func testChannelContractConstants() {
    XCTAssertEqual("org.hashilabs.eudaemonia/model_files", ModelFilesChannelCodec.channelName)
    XCTAssertEqual("getDeviceInfo", ModelFilesChannelCodec.methodGetDeviceInfo)
    XCTAssertEqual("status", ModelFilesChannelCodec.methodStatus)
    XCTAssertEqual("download", ModelFilesChannelCodec.methodDownload)
    XCTAssertEqual("cancel", ModelFilesChannelCodec.methodCancel)
    XCTAssertEqual("delete", ModelFilesChannelCodec.methodDelete)
    XCTAssertEqual("onChanged", ModelFilesChannelCodec.methodOnChanged)
  }

  func testDecodesQueriesWithIntOrLongSizes() throws {
    let queries = try ModelFilesChannelCodec.decodeQueries([
      "files": [
        ["relativePath": "a.gguf", "sizeBytes": NSNumber(value: Int32(12))],
        ["relativePath": "b/c.onnx", "sizeBytes": NSNumber(value: Int64(3_000_000_000))],
      ]
    ])

    XCTAssertEqual(
      [ModelFileQuery(relativePath: "a.gguf", sizeBytes: 12), ModelFileQuery(relativePath: "b/c.onnx", sizeBytes: 3_000_000_000)],
      queries)
  }

  func testDecodesDownload() throws {
    let request = try ModelFilesChannelCodec.decodeDownload([
      "relativePath": "qwen3-4b.gguf",
      "urls": ["https://example.org/q.gguf"],
      "sha256": String(repeating: "ab", count: 32),
      "sizeBytes": NSNumber(value: Int64(2_500_000_000)),
      "title": "Language model",
      "wifiOnly": false,
    ])

    XCTAssertEqual(
      ModelDownloadRequest(
        relativePath: "qwen3-4b.gguf", urls: ["https://example.org/q.gguf"], sha256: String(repeating: "ab", count: 32),
        sizeBytes: 2_500_000_000, title: "Language model", wifiOnly: false),
      request)
  }

  private func downloadArguments(_ urls: Any?) -> [String: Any] {
    var arguments: [String: Any] = [
      "relativePath": "qwen3-4b.gguf",
      "sha256": String(repeating: "ab", count: 32),
      "sizeBytes": NSNumber(value: Int64(2_500_000_000)),
      "title": "Language model",
      "wifiOnly": false,
    ]
    arguments["urls"] = urls ?? NSNull()
    return arguments
  }

  func testDecodesTheAddressesInTheOrderTheyAreTried() throws {
    let request = try ModelFilesChannelCodec.decodeDownload(
      downloadArguments(["https://first.example/q.gguf", "https://second.example/q.gguf?x=1"])
    )

    XCTAssertEqual(["https://first.example/q.gguf", "https://second.example/q.gguf?x=1"], request.urls)
  }

  func testBadAddressListsAreRejected() {
    let bad: [(String, Any?)] = [
      ("no list at all", nil),
      ("a string instead of a list", "https://example.org/q.gguf"),
      ("an empty list", [String]()),
      ("a blank entry", ["https://example.org/q.gguf", " "]),
      ("an empty entry", [""]),
      ("a plain http entry", ["http://example.org/q.gguf"]),
      ("a non-http scheme", ["ftp://example.org/q.gguf", "https://example.org/q.gguf"]),
      ("an entry that is not a string", ["https://example.org/q.gguf", NSNumber(value: 5)] as [Any]),
      ("a null entry", ["https://example.org/q.gguf", NSNull()] as [Any]),
    ]
    for (label, urls) in bad {
      assertInvalid(label) { _ = try ModelFilesChannelCodec.decodeDownload(downloadArguments(urls)) }
    }
  }

  func testTheOldSingleUrlKeyIsNotAccepted() {
    var old = downloadArguments(nil)
    old.removeValue(forKey: "urls")
    old["url"] = "https://example.org/q.gguf"

    assertInvalid { _ = try ModelFilesChannelCodec.decodeDownload(old) }
  }

  func testMissingArgumentsAreRejected() {
    assertInvalid { _ = try ModelFilesChannelCodec.decodeQueries(nil) }
    assertInvalid { _ = try ModelFilesChannelCodec.decodeQueries(["files": [["relativePath": "a"]]]) }
    assertInvalid { _ = try ModelFilesChannelCodec.decodeDownload(["relativePath": "a.gguf"]) }
    assertInvalid { _ = try ModelFilesChannelCodec.decodeRelativePath([String: Any]()) }
  }

  func testEncodesDeviceInfo() {
    let info = ModelFilesChannelCodec.encodeDeviceInfo(
      totalRamBytes: 7_680 * 1024 * 1024 + 123, freeStorageBytes: 50_000_000_000)

    XCTAssertEqual(["freeStorageBytes", "totalRamMb"], info.keys.sorted())
    XCTAssertEqual(7_680, info["totalRamMb"] as? Int, "RAM goes to Dart as an int of whole MB")
    XCTAssertEqual(50_000_000_000, info["freeStorageBytes"] as? Int64)
  }

  // iOS only: the Flutter codec gives Dart's bool and int both as NSNumber.

  func testABooleanIsNotTakenForANumberNorANumberForABoolean() {
    var sizeAsBool = downloadArguments(["https://example.org/q.gguf"])
    sizeAsBool["sizeBytes"] = true
    assertInvalid("sizeBytes: true") { _ = try ModelFilesChannelCodec.decodeDownload(sizeAsBool) }

    var wifiAsNumber = downloadArguments(["https://example.org/q.gguf"])
    wifiAsNumber["wifiOnly"] = NSNumber(value: 1)
    assertInvalid("wifiOnly: 1") { _ = try ModelFilesChannelCodec.decodeDownload(wifiAsNumber) }

    var wifiAsBool = downloadArguments(["https://example.org/q.gguf"])
    wifiAsBool["wifiOnly"] = NSNumber(value: true)
    XCTAssertEqual(true, try? ModelFilesChannelCodec.decodeDownload(wifiAsBool).wifiOnly)
  }
}
