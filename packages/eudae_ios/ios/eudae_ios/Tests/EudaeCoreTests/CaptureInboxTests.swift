// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/CaptureInboxTest.kt case for case,
// plus the iOS-only exclusion of the inbox from backups.
import Foundation
import XCTest

@testable import EudaeCore

final class CaptureInboxTests: XCTestCase {
  private var tmp: TemporaryFolder!
  private var dir: URL!
  private var inbox: CaptureInbox!

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
    dir = tmp.root.appendingPathComponent("capture_inbox", isDirectory: true)
    inbox = CaptureInbox(directory: dir)
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  private func writePart(_ startedAtMs: Int64, dataBytes: Int) -> URL {
    let part = inbox.newPartFile(startedAtMs: startedAtMs)
    writeBytes(part, [UInt8](repeating: 0, count: WavFileWriter.headerBytes) + [UInt8](repeating: 3, count: dataBytes))
    return part
  }

  private func isDirectory(_ url: URL) -> Bool {
    var isDir: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
  }

  func testNewPartFileIsNamedAfterStartTimeInsideCreatedDirectory() {
    let part = inbox.newPartFile(startedAtMs: 1_700_000_000_123)

    XCTAssertEqual(dir.appendingPathComponent("1700000000123.wav.part"), part)
    XCTAssertTrue(isDirectory(dir))
  }

  func testCommitRenamesPartToWavAndReturnsIt() {
    let part = writePart(42, dataBytes: 100)
    let content = fileBytes(part)

    let committed = inbox.commit(part)

    XCTAssertEqual(dir.appendingPathComponent("42.wav"), committed)
    XCTAssertFalse(fileExists(part))
    XCTAssertEqual(content, fileBytes(committed!))
  }

  func testDiscardDeletesPartFile() {
    let part = writePart(7, dataBytes: 10)

    inbox.discard(part)

    XCTAssertFalse(fileExists(part))
    XCTAssertTrue(inbox.listCommitted().isEmpty)
  }

  func testListCommittedIsSortedByStartTimeAndIgnoresPartsAndForeignFiles() {
    _ = inbox.commit(writePart(300, dataBytes: 10))
    _ = inbox.commit(writePart(100, dataBytes: 10))
    _ = inbox.commit(writePart(200, dataBytes: 10))
    _ = writePart(50, dataBytes: 10)
    try! "x".write(to: dir.appendingPathComponent("notes.txt"), atomically: false, encoding: .utf8)
    try! "x".write(to: dir.appendingPathComponent("abc.wav"), atomically: false, encoding: .utf8)

    let listed = inbox.listCommitted()

    XCTAssertEqual([100, 200, 300], listed.map(\.startedAtMs))
    XCTAssertEqual(dir.appendingPathComponent("100.wav"), listed.first?.file)
  }

  func testListCommittedIsEmptyWhenDirectoryIsMissing() {
    XCTAssertTrue(inbox.listCommitted().isEmpty)
  }

  func testSalvageCommitsLongEnoughPartWithRepairedHeaderAndDeletesTooShortOne() {
    let minimum = CaptureInbox.minSalvageDataBytes
    let longPart = writePart(1000, dataBytes: minimum + 2)
    let shortPart = writePart(2000, dataBytes: minimum)

    let salvaged = inbox.salvageStaleParts()

    let committed = dir.appendingPathComponent("1000.wav")
    XCTAssertEqual([committed], salvaged)
    XCTAssertFalse(fileExists(longPart))
    XCTAssertFalse(fileExists(shortPart))
    XCTAssertFalse(fileExists(dir.appendingPathComponent("2000.wav")))
    XCTAssertEqual(Int32(minimum + 2), LittleEndianHeader(committed).int32(40))
    XCTAssertEqual([1000], inbox.listCommitted().map(\.startedAtMs))
  }

  func testMinimumSalvageLengthIsThreeTenthsOfASecond() {
    XCTAssertEqual(9600, CaptureInbox.minSalvageDataBytes)
  }

  // iOS only: nothing in the inbox goes into an iCloud or computer backup until the user decides (R-iOS 5).
  func testInboxCreatedForBackupExclusionIsMarkedExcludedFromBackup() throws {
    let excluded = CaptureInbox(directory: dir, excludedFromBackup: true)

    _ = excluded.newPartFile(startedAtMs: 1)

    let values = try URL(fileURLWithPath: dir.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
    XCTAssertEqual(true, values.isExcludedFromBackup)
  }
}
