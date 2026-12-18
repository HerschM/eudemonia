import EudaeCore
import Foundation
import UIKit

/// The process-wide model file service of the iOS app (Android's `SharedModelDownloads`): one
/// coordinator and one transport per process, independent of any Flutter engine, so an engine that
/// comes and goes never starts a second hash of the same file or a second transfer.
///
/// Every channel call runs on `workQueue`, one at a time (Kotlin's single-thread executor);
/// verification has its own queue so `status` keeps answering while a large file is hashed.
final class EudaeModelFiles {
  static let shared = EudaeModelFiles()

  /// `Application Support/models`: the root the relative paths are below (Android: the app's external
  /// files dir), with `model_downloads/` for the part files. Kept out of backups: the files can be
  /// downloaded again and are far too large for an iCloud backup.
  static var rootDirectory: URL {
    applicationSupport.appendingPathComponent("models", isDirectory: true)
  }

  /// `Application Support/model_downloads_state`: the download records and the transfer table, out of
  /// backups too (they mean nothing without the files).
  static var stateDirectory: URL {
    applicationSupport.appendingPathComponent("model_downloads_state", isDirectory: true)
  }

  private static var applicationSupport: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  }

  let workQueue = DispatchQueue(label: "org.hashilabs.eudaemonia.model_files")
  let coordinator: ModelDownloadCoordinator
  private let engine: ModelTransferEngine
  private let backgroundTime = DownloadBackgroundTime()
  private let lock = NSLock()
  private var listener: (owner: ObjectIdentifier, notify: () -> Void)?
  private var observers: [NSObjectProtocol] = []

  private init() {
    let root = EudaeModelFiles.rootDirectory
    EudaeModelFiles.prepareExcludedDirectory(root)
    EudaeModelFiles.prepareExcludedDirectory(EudaeModelFiles.stateDirectory)
    let state = EudaeModelFiles.stateDirectory
    engine = ModelTransferEngine(
      rootDir: root,
      table: FileModelTransferTableStore(file: state.appendingPathComponent(FileModelTransferTableStore.fileName)),
      fetcher: URLSessionModelFetcher(),
      network: PathModelNetworkMonitor(),
      environment: ModelTransferEnvironment(
        nowMs: { Int64(Date().timeIntervalSince1970 * 1000) },
        schedule: { delayMs, work in
          DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(Int(delayMs)), execute: work)
        },
        random: { Int.random(in: 0..<max($0, 1)) },
        freeSpaceBytes: { EudaeModelFiles.freeSpaceBytes(root) }
      )
    )
    let verifier = Sha256Verifier()
    var notify: () -> Void = {}
    let verifyQueue = DispatchQueue(label: "org.hashilabs.eudaemonia.model_file_verifier", qos: .utility)
    coordinator = ModelDownloadCoordinator(
      rootDir: root,
      store: FileModelDownloadRecordStore(file: state.appendingPathComponent(FileModelDownloadRecordStore.fileName)),
      transport: engine,
      freeSpaceBytes: { EudaeModelFiles.freeSpaceBytes(root) },
      hasher: verifier.hexDigest,
      runVerification: { task in verifyQueue.async(execute: task) },
      onChanged: { notify() }
    )
    notify = { [weak self] in self?.notifyChanged() }

    // Android's download-complete broadcast: finalise at once, then tell Dart.
    engine.onTransferEnded = { [weak self] in
      guard let self else { return }
      self.workQueue.async {
        self.coordinator.reconcile()
        self.notifyChanged()
      }
    }
    engine.onActiveChanged = { [weak self] active in
      DispatchQueue.main.async { self?.backgroundTime.setActive(active) }
    }
    backgroundTime.onExpired = { [weak self] in self?.engine.suspend() }
    let center = NotificationCenter.default
    for name in [UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification] {
      observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.engine.resume() })
    }
    engine.start()
  }

  /// The channel of the engine attached last is told `onChanged`; an older one is replaced.
  func setListener(_ owner: AnyObject, _ notify: @escaping () -> Void) {
    lock.lock()
    listener = (ObjectIdentifier(owner), notify)
    lock.unlock()
  }

  func clearListener(_ owner: AnyObject) {
    lock.lock()
    if listener?.owner == ObjectIdentifier(owner) { listener = nil }
    lock.unlock()
  }

  private func notifyChanged() {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.lock.lock()
      let notify = self.listener?.notify
      self.lock.unlock()
      notify?()
    }
  }

  /// Total memory and the free storage an app can count on for something the user asked for.
  func deviceInfo() -> [String: Any] {
    ModelFilesChannelCodec.encodeDeviceInfo(
      totalRamBytes: Int64(clamping: ProcessInfo.processInfo.physicalMemory),
      freeStorageBytes: EudaeModelFiles.freeSpaceBytes(EudaeModelFiles.rootDirectory)
    )
  }

  static func freeSpaceBytes(_ directory: URL) -> Int64 {
    let values = try? directory.resourceValues(forKeys: [
      .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
    ])
    if let important = values?.volumeAvailableCapacityForImportantUsage { return important }
    return Int64(values?.volumeAvailableCapacity ?? 0)
  }

  private static func prepareExcludedDirectory(_ directory: URL) {
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var marked = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do {
      try marked.setResourceValues(values)
    } catch {
      NSLog("EudaeModelFiles: unable to exclude \(directory.lastPathComponent) from backups: \(error.localizedDescription)")
    }
  }
}
