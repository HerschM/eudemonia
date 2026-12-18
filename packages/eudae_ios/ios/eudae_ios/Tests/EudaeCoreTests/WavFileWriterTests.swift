// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/WavFileWriterTest.kt case for case.
import Foundation
import XCTest

@testable import EudaeCore

final class WavFileWriterTests: XCTestCase {
  private var tmp: TemporaryFolder!

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  private func assertValidHeader(_ file: URL, dataBytes: Int, file sourceFile: StaticString = #filePath, line: UInt = #line) {
    let h = LittleEndianHeader(file)
    XCTAssertEqual("RIFF", h.tag(0), file: sourceFile, line: line)
    XCTAssertEqual(Int32(36 + dataBytes), h.int32(4), file: sourceFile, line: line)
    XCTAssertEqual("WAVE", h.tag(8), file: sourceFile, line: line)
    XCTAssertEqual("fmt ", h.tag(12), file: sourceFile, line: line)
    XCTAssertEqual(16, h.int32(16), file: sourceFile, line: line)
    XCTAssertEqual(1, h.int16(20), file: sourceFile, line: line)  // PCM
    XCTAssertEqual(1, h.int16(22), file: sourceFile, line: line)  // mono
    XCTAssertEqual(16000, h.int32(24), file: sourceFile, line: line)
    XCTAssertEqual(32000, h.int32(28), file: sourceFile, line: line)  // byte rate
    XCTAssertEqual(2, h.int16(32), file: sourceFile, line: line)  // block align
    XCTAssertEqual(16, h.int16(34), file: sourceFile, line: line)  // bits per sample
    XCTAssertEqual("data", h.tag(36), file: sourceFile, line: line)
    XCTAssertEqual(Int32(dataBytes), h.int32(40), file: sourceFile, line: line)
    XCTAssertEqual(Int64(WavFileWriter.headerBytes + dataBytes), fileLength(file), file: sourceFile, line: line)
  }

  func testNewWriterLeavesHeaderPlaceholderWithZeroSizes() throws {
    let file = tmp.newFile("a.wav")
    let writer = try WavFileWriter(url: file)

    XCTAssertEqual(Int64(WavFileWriter.headerBytes), fileLength(file))
    XCTAssertEqual(0, LittleEndianHeader(file).int32(40))
    _ = try writer.finish()
  }

  func testFinishPatchesRiffAndDataSizes() throws {
    let file = tmp.newFile("b.wav")
    let writer = try WavFileWriter(url: file)
    try writer.write(Data(repeating: 1, count: 3200))
    try writer.write(Data(repeating: 2, count: 10).prefix(4))

    let dataBytes = try writer.finish()

    XCTAssertEqual(3204, dataBytes)
    assertValidHeader(file, dataBytes: 3204)
  }

  func testDurationIsDerivedFromDataBytes() {
    XCTAssertEqual(1000, WavFileWriter.durationMs(forDataBytes: 32000))
    XCTAssertEqual(300, WavFileWriter.durationMs(forDataBytes: 9600))
    XCTAssertEqual(0, WavFileWriter.durationMs(forDataBytes: 0))
  }

  func testRepairHeaderFixesFileWhoseHeaderWasNeverFinished() throws {
    let file = tmp.newFile("killed.wav")
    // What a killed process leaves behind: the placeholder header plus raw PCM.
    writeBytes(file, [UInt8](repeating: 0, count: WavFileWriter.headerBytes) + [UInt8](repeating: 7, count: 1000))

    XCTAssertTrue(try WavFileWriter.repairHeader(file))

    assertValidHeader(file, dataBytes: 1000)
  }

  func testRepairHeaderDropsTrailingHalfSample() throws {
    let file = tmp.newFile("odd.wav")
    writeBytes(file, [UInt8](repeating: 0, count: WavFileWriter.headerBytes + 1001))

    XCTAssertTrue(try WavFileWriter.repairHeader(file))

    assertValidHeader(file, dataBytes: 1000)
  }

  func testRepairHeaderRejectsFileShorterThanHeader() throws {
    let file = tmp.newFile("short.wav")
    writeBytes(file, [UInt8](repeating: 0, count: 10))

    XCTAssertFalse(try WavFileWriter.repairHeader(file))
  }

  // Not in the Kotlin test: the header bytes of a whole second, byte for byte, as Kotlin writes them.
  func testHeaderBytesMatchTheKotlinWriterExactly() {
    let expected: [UInt8] = [
      0x52, 0x49, 0x46, 0x46, 0x24, 0x7D, 0x00, 0x00, 0x57, 0x41, 0x56, 0x45,  // RIFF, 36 + 32000, WAVE
      0x66, 0x6D, 0x74, 0x20, 0x10, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,  // fmt , 16, PCM, mono
      0x80, 0x3E, 0x00, 0x00, 0x00, 0x7D, 0x00, 0x00, 0x02, 0x00, 0x10, 0x00,  // 16000, 32000, 2, 16
      0x64, 0x61, 0x74, 0x61, 0x00, 0x7D, 0x00, 0x00,  // data, 32000
    ]
    XCTAssertEqual(expected, [UInt8](WavFileWriter.header(dataBytes: 32000)))
  }
}
