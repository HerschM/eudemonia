import Foundation

/// A finished capture waiting in the inbox for Dart to ingest.
public struct CommittedCapture: Equatable {
  public let file: URL
  public let startedAtMs: Int64

  public init(file: URL, startedAtMs: Int64) {
    self.file = file
    self.startedAtMs = startedAtMs
  }
}

/// The directory finished recordings are handed over through; the same layout as `CaptureInbox.kt`.
///
/// A recording is written to `<startedAtMs>.wav.part` and renamed to `<startedAtMs>.wav`
/// once complete, so a `.wav` file is always whole. Exactly one writer per file: after
/// `commit(_:)` native code never touches the file again; Dart moves it out of the inbox.
public final class CaptureInbox {
  static let wavSuffix = ".wav"
  static let partSuffix = ".wav.part"

  /// A stale part shorter than this (0.3 s of audio) holds nothing worth keeping.
  public static let minSalvageDataBytes = WavFileWriter.byteRate * 3 / 10

  public let directory: URL
  private let excludedFromBackup: Bool

  /// With `excludedFromBackup` the directory is marked so that nothing in it goes into a backup
  /// (on iOS: iCloud and computer backups), each time it is made ready for a new part.
  public init(directory: URL, excludedFromBackup: Bool = false) {
    self.directory = directory
    self.excludedFromBackup = excludedFromBackup
  }

  public func newPartFile(startedAtMs: Int64) -> URL {
    prepareDirectory()
    return directory.appendingPathComponent("\(startedAtMs)\(CaptureInbox.partSuffix)")
  }

  /// Atomically renames `part` to its `.wav` name; returns nil if the rename failed.
  public func commit(_ part: URL) -> URL? {
    var name = part.lastPathComponent
    if name.hasSuffix(CaptureInbox.partSuffix) { name.removeLast(CaptureInbox.partSuffix.count) }
    let target = directory.appendingPathComponent(name + CaptureInbox.wavSuffix)
    // rename(2), as java.io.File.renameTo: atomic, and it replaces a file already at the target.
    return rename(part.path, target.path) == 0 ? target : nil
  }

  public func discard(_ part: URL) {
    try? FileManager.default.removeItem(at: part)
  }

  public func listCommitted() -> [CommittedCapture] {
    names()
      .compactMap { name -> CommittedCapture? in
        guard let startedAtMs = CaptureInbox.committedStartTime(name) else { return nil }
        let file = directory.appendingPathComponent(name)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
          return nil
        }
        return CommittedCapture(file: file, startedAtMs: startedAtMs)
      }
      .sorted { $0.startedAtMs < $1.startedAtMs }
  }

  /// Recovers part files left by a process that died mid-recording: keeps those with more
  /// than `minSalvageDataBytes` of audio (header repaired, then committed) and deletes
  /// the rest. Must only run while nothing is recording. Returns the committed files.
  public func salvageStaleParts() -> [URL] {
    let parts = names().filter { $0.hasSuffix(CaptureInbox.partSuffix) }.map { directory.appendingPathComponent($0) }
    var salvaged: [URL] = []
    for part in parts {
      // One unreadable part must not stop the others from being recovered.
      do {
        let dataBytes = WavFileWriter.fileLength(part) - Int64(WavFileWriter.headerBytes)
        if dataBytes > Int64(CaptureInbox.minSalvageDataBytes), try WavFileWriter.repairHeader(part) {
          // A failed rename leaves the part for the next salvage rather than losing it.
          if let committed = commit(part) { salvaged.append(committed) }
        } else {
          discard(part)
        }
      } catch {}
    }
    return salvaged
  }

  /// The start time in `<digits>.wav`, nil for any other name (the Kotlin `^(\d+)\.wav$`).
  static func committedStartTime(_ name: String) -> Int64? {
    guard name.hasSuffix(wavSuffix) else { return nil }
    let digits = name.dropLast(wavSuffix.count)
    guard !digits.isEmpty, digits.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }) else { return nil }
    return Int64(digits)
  }

  private func names() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
  }

  private func prepareDirectory() {
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    guard excludedFromBackup else { return }
    var marked = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do {
      try marked.setResourceValues(values)
    } catch {
      NSLog("CaptureInbox: unable to exclude the inbox from backups: \(error.localizedDescription)")
    }
  }
}
