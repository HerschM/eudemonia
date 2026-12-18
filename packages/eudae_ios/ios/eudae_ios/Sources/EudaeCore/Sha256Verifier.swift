import CryptoKit
import Foundation

/// Streams a file through SHA-256, one buffer at a time, never the whole file in memory; a multi-GB
/// model takes seconds, so never call it on the main thread. The counterpart of `Sha256Verifier.kt`.
public final class Sha256Verifier {
  public static let bufferBytes = 1024 * 1024

  public init() {}

  /// Lower-case hex SHA-256 of `file`.
  public func hexDigest(_ file: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    var hasher = SHA256()
    while true {
      let chunk: Data? = try autoreleasepool { try handle.read(upToCount: Sha256Verifier.bufferBytes) }
      guard let chunk, !chunk.isEmpty else { break }
      hasher.update(data: chunk)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }

  public func matches(_ file: URL, _ expectedHex: String) throws -> Bool {
    try hexDigest(file).caseInsensitiveCompare(expectedHex) == .orderedSame
  }
}
