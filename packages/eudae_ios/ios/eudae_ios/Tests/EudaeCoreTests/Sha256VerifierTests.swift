// Mirrors android/app/src/test/kotlin/org/hashilabs/eudaemonia/Sha256VerifierTest.kt case for case.
import CryptoKit
import Foundation
import XCTest

@testable import EudaeCore

final class Sha256VerifierTests: XCTestCase {
  private var tmp: TemporaryFolder!
  private let verifier = Sha256Verifier()

  override func setUp() {
    super.setUp()
    tmp = TemporaryFolder()
  }

  override func tearDown() {
    tmp.delete()
    super.tearDown()
  }

  func testKnownVectors() throws {
    let abc = tmp.newFile("abc")
    try Data("abc".utf8).write(to: abc)
    let empty = tmp.newFile("empty")

    XCTAssertEqual("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", try verifier.hexDigest(abc))
    XCTAssertEqual("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", try verifier.hexDigest(empty))
  }

  func testFileLargerThanOneBufferHashesLikeTheWholeContent() throws {
    let bytes = Data((0..<(Sha256Verifier.bufferBytes * 2 + 12_345)).map { UInt8(truncatingIfNeeded: $0 * 31 + 7) })
    let file = tmp.newFile("big.bin")
    try bytes.write(to: file)
    let expected = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()

    XCTAssertEqual(expected, try verifier.hexDigest(file))
    XCTAssertTrue(try verifier.matches(file, expected))
    XCTAssertTrue(try verifier.matches(file, expected.uppercased()), "comparison ignores case")
  }

  func testMismatchIsDetected() throws {
    let file = tmp.newFile("abc")
    try Data("abd".utf8).write(to: file)

    XCTAssertFalse(try verifier.matches(file, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
  }
}
