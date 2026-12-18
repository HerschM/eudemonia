import Foundation

/// A model file transfer handed to the transport and not yet finalised; the same fields and the same
/// text form as `ModelDownloadRecord.kt`, so the documented behaviour (resume, what moves on to the
/// next address) is identical on both platforms.
///
/// `urls` are the addresses of the file in the order they are tried and `urlIndex` the one this
/// transfer comes from; `title` and `wifiOnly` are kept so the next address is started exactly as the
/// first was. A record in the oldest form (`downloadId|sha256|sizeBytes`) decodes as a single-address
/// download: no `urls`, index 0.
public struct ModelDownloadRecord: Equatable {
  public let relativePath: String
  public let downloadId: Int64
  public let sha256: String
  public let sizeBytes: Int64
  public let urls: [String]
  public let urlIndex: Int
  public let title: String
  public let wifiOnly: Bool

  public init(
    relativePath: String, downloadId: Int64, sha256: String, sizeBytes: Int64, urls: [String] = [],
    urlIndex: Int = 0, title: String = "", wifiOnly: Bool = true
  ) {
    self.relativePath = relativePath
    self.downloadId = downloadId
    self.sha256 = sha256
    self.sizeBytes = sizeBytes
    self.urls = urls
    self.urlIndex = urlIndex
    self.title = title
    self.wifiOnly = wifiOnly
  }

  /// True when the transfer comes from an address that has another one after it.
  public var hasNextAddress: Bool { urlIndex + 1 < urls.count }

  /// The same record moved to another transfer (Kotlin's `copy(downloadId:, urlIndex:)`).
  public func moved(toDownloadId id: Int64, urlIndex index: Int) -> ModelDownloadRecord {
    ModelDownloadRecord(
      relativePath: relativePath, downloadId: id, sha256: sha256, sizeBytes: sizeBytes, urls: urls, urlIndex: index,
      title: title, wifiOnly: wifiOnly)
  }

  /// `downloadId|sha256|sizeBytes|urlIndex|wifiOnly|title|urls`. The title and each address are
  /// percent-encoded as Java's `URLEncoder` does, so neither `|` nor `,` of the text can break the
  /// fields, and the addresses are joined with `,`.
  public func encode() -> String {
    [
      String(downloadId),
      sha256,
      String(sizeBytes),
      String(urlIndex),
      wifiOnly ? "1" : "0",
      JavaFormEncoding.encode(title),
      urls.map(JavaFormEncoding.encode).joined(separator: ","),
    ].joined(separator: "|")
  }

  static let legacyFields = 3
  static let fields = 7

  public static func decode(_ relativePath: String, _ encoded: String?) -> ModelDownloadRecord? {
    guard let encoded else { return nil }
    let parts = encoded.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    guard parts.count == legacyFields || parts.count == fields else { return nil }
    guard let id = Int64(parts[0]), let size = Int64(parts[2]) else { return nil }
    if parts.count == legacyFields {
      return ModelDownloadRecord(relativePath: relativePath, downloadId: id, sha256: parts[1], sizeBytes: size)
    }
    guard let index = Int(parts[3]), index >= 0 else { return nil }
    let wifiOnly: Bool
    switch parts[4] {
    case "1": wifiOnly = true
    case "0": wifiOnly = false
    default: return nil
    }
    var urls: [String] = []
    if !parts[6].isEmpty {
      for part in parts[6].split(separator: ",", omittingEmptySubsequences: false) {
        guard let url = JavaFormEncoding.decode(String(part)) else { return nil }
        urls.append(url)
      }
    }
    guard let title = JavaFormEncoding.decode(parts[5]) else { return nil }
    return ModelDownloadRecord(
      relativePath: relativePath, downloadId: id, sha256: parts[1], sizeBytes: size, urls: urls, urlIndex: index,
      title: title, wifiOnly: wifiOnly)
  }
}

/// `java.net.URLEncoder` / `URLDecoder` with UTF-8: letters, digits and `.-*_` stay, a space is `+`,
/// every other byte is `%XX` (upper case). Decoding fails, as Java's throws, on a broken `%` escape.
enum JavaFormEncoding {
  static func encode(_ text: String) -> String {
    var out = ""
    for byte in text.utf8 {
      switch byte {
      case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
        UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "*"),
        UInt8(ascii: "_"):
        out.unicodeScalars.append(Unicode.Scalar(byte))
      case UInt8(ascii: " "):
        out.append("+")
      default:
        out.append(String(format: "%%%02X", byte))
      }
    }
    return out
  }

  static func decode(_ text: String) -> String? {
    var bytes: [UInt8] = []
    var input = Array(text.utf8)[...]
    while let byte = input.popFirst() {
      switch byte {
      case UInt8(ascii: "+"):
        bytes.append(UInt8(ascii: " "))
      case UInt8(ascii: "%"):
        guard input.count >= 2, let high = hexValue(input.popFirst()!), let low = hexValue(input.popFirst()!) else {
          return nil
        }
        bytes.append(high << 4 | low)
      default:
        bytes.append(byte)
      }
    }
    return String(decoding: bytes, as: UTF8.self)
  }

  private static func hexValue(_ byte: UInt8) -> UInt8? {
    switch byte {
    case UInt8(ascii: "0")...UInt8(ascii: "9"): return byte - UInt8(ascii: "0")
    case UInt8(ascii: "a")...UInt8(ascii: "f"): return byte - UInt8(ascii: "a") + 10
    case UInt8(ascii: "A")...UInt8(ascii: "F"): return byte - UInt8(ascii: "A") + 10
    default: return nil
    }
  }
}

/// Keeps transfer records across the end of the process, keyed by relative path.
public protocol ModelDownloadRecordStore: AnyObject {
  func get(_ relativePath: String) -> ModelDownloadRecord?
  func all() -> [ModelDownloadRecord]
  func put(_ record: ModelDownloadRecord)
  func remove(_ relativePath: String)
}

/// The counterpart of Android's preferences file `eudaemonia_model_downloads`: a property list of
/// `relativePath → encoded record`, rewritten atomically on every change so the id survives the end of
/// the process right after (Android uses `commit`, not `apply`, for the same reason).
public final class FileModelDownloadRecordStore: ModelDownloadRecordStore {
  public static let fileName = "eudaemonia_model_downloads.plist"

  private let file: URL
  private let lock = NSLock()

  public init(file: URL) {
    self.file = file
  }

  public func get(_ relativePath: String) -> ModelDownloadRecord? {
    lock.lock()
    defer { lock.unlock() }
    return ModelDownloadRecord.decode(relativePath, read()[relativePath])
  }

  public func all() -> [ModelDownloadRecord] {
    lock.lock()
    defer { lock.unlock() }
    return read().sorted { $0.key < $1.key }.compactMap { ModelDownloadRecord.decode($0.key, $0.value) }
  }

  public func put(_ record: ModelDownloadRecord) {
    lock.lock()
    defer { lock.unlock() }
    var entries = read()
    entries[record.relativePath] = record.encode()
    write(entries)
  }

  public func remove(_ relativePath: String) {
    lock.lock()
    defer { lock.unlock() }
    var entries = read()
    guard entries.removeValue(forKey: relativePath) != nil else { return }
    write(entries)
  }

  private func read() -> [String: String] {
    guard let data = try? Data(contentsOf: file),
      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    else { return [:] }
    return plist.compactMapValues { $0 as? String }
  }

  private func write(_ entries: [String: String]) {
    do {
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      let data = try PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0)
      try data.write(to: file, options: .atomic)
    } catch {
      NSLog("ModelDownloads: unable to save the download records: \(error.localizedDescription)")
    }
  }
}
