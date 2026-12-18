import CoreFoundation
import Foundation

/// Dart's request to fetch one model file; `urls` are its addresses, the first tried first.
public struct ModelDownloadRequest: Equatable {
  public let relativePath: String
  public let urls: [String]
  public let sha256: String
  public let sizeBytes: Int64
  public let title: String
  public let wifiOnly: Bool

  public init(relativePath: String, urls: [String], sha256: String, sizeBytes: Int64, title: String, wifiOnly: Bool) {
    self.relativePath = relativePath
    self.urls = urls
    self.sha256 = sha256
    self.sizeBytes = sizeBytes
    self.title = title
    self.wifiOnly = wifiOnly
  }
}

/// One file Dart asks the state of.
public struct ModelFileQuery: Equatable {
  public let relativePath: String
  public let sizeBytes: Int64

  public init(relativePath: String, sizeBytes: Int64) {
    self.relativePath = relativePath
    self.sizeBytes = sizeBytes
  }
}

/// A request Dart should never send (Kotlin's `IllegalArgumentException`); answered `INVALID_ARGUMENT`.
public struct ModelFilesArgumentError: Error, Equatable, CustomStringConvertible {
  public let message: String

  public init(_ message: String) {
    self.message = message
  }

  public var description: String { message }
}

/// Message shapes of the `org.hashilabs.eudaemonia/model_files` method channel; the same names, keys
/// and checks as `ModelFilesChannelCodec.kt`. Values arrive as the Flutter codec gives them on iOS:
/// `NSNumber` for numbers and booleans (told apart here, as Kotlin's `Number` and `Boolean` are),
/// `NSNull` for null.
public enum ModelFilesChannelCodec {
  public static let channelName = "org.hashilabs.eudaemonia/model_files"
  public static let methodGetDeviceInfo = "getDeviceInfo"
  public static let methodStatus = "status"
  public static let methodDownload = "download"
  public static let methodCancel = "cancel"
  public static let methodDelete = "delete"

  /// Native to Dart, no payload: a transfer completed or a verification finished.
  public static let methodOnChanged = "onChanged"

  static let bytesPerMb: Int64 = 1024 * 1024
  static let httpsPrefix = "https://"

  public static func decodeQueries(_ arguments: Any?) throws -> [ModelFileQuery] {
    guard let files = (arguments as? [String: Any])?["files"] as? [Any] else {
      throw ModelFilesArgumentError("files is required")
    }
    return try files.map { entry in
      guard let map = entry as? [String: Any] else { throw ModelFilesArgumentError("each file must be a map") }
      return ModelFileQuery(relativePath: try string(map, "relativePath"), sizeBytes: try long(map, "sizeBytes"))
    }
  }

  public static func decodeDownload(_ arguments: Any?) throws -> ModelDownloadRequest {
    guard let map = arguments as? [String: Any] else { throw ModelFilesArgumentError("arguments are required") }
    return ModelDownloadRequest(
      relativePath: try string(map, "relativePath"),
      urls: try addresses(map, "urls"),
      sha256: try string(map, "sha256"),
      sizeBytes: try long(map, "sizeBytes"),
      title: try string(map, "title"),
      wifiOnly: try bool(map, "wifiOnly")
    )
  }

  public static func decodeRelativePath(_ arguments: Any?) throws -> String {
    guard let map = arguments as? [String: Any] else { throw ModelFilesArgumentError("arguments are required") }
    return try string(map, "relativePath")
  }

  /// Only the two keys Dart reads: memory in whole MB (an int) and free storage in bytes.
  public static func encodeDeviceInfo(totalRamBytes: Int64, freeStorageBytes: Int64) -> [String: Any] {
    ["totalRamMb": Int(totalRamBytes / bytesPerMb), "freeStorageBytes": freeStorageBytes]
  }

  /// The addresses of one file: a non-empty list of `https://` strings, none blank.
  private static func addresses(_ map: [String: Any], _ key: String) throws -> [String] {
    guard let list = map[key] as? [Any] else { throw ModelFilesArgumentError("\(key) is required") }
    guard !list.isEmpty else { throw ModelFilesArgumentError("\(key) must not be empty") }
    return try list.map { entry in
      guard let address = entry as? String else { throw ModelFilesArgumentError("each of \(key) must be a string") }
      guard !isBlank(address) else { throw ModelFilesArgumentError("\(key) must not hold a blank address") }
      guard address.hasPrefix(httpsPrefix) else { throw ModelFilesArgumentError("each of \(key) must be an https address") }
      return address
    }
  }

  static func isBlank(_ text: String) -> Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private static func string(_ map: [String: Any], _ key: String) throws -> String {
    guard let value = map[key] as? String else { throw ModelFilesArgumentError("\(key) is required") }
    return value
  }

  // Dart ints arrive as NSNumber whatever their size; a boolean is an NSNumber too and is refused.
  private static func long(_ map: [String: Any], _ key: String) throws -> Int64 {
    guard let number = map[key] as? NSNumber, !isBoolean(number) else {
      throw ModelFilesArgumentError("\(key) is required")
    }
    return number.int64Value
  }

  private static func bool(_ map: [String: Any], _ key: String) throws -> Bool {
    guard let number = map[key] as? NSNumber, isBoolean(number) else {
      throw ModelFilesArgumentError("\(key) is required")
    }
    return number.boolValue
  }

  private static func isBoolean(_ number: NSNumber) -> Bool {
    CFGetTypeID(number) == CFBooleanGetTypeID()
  }
}
