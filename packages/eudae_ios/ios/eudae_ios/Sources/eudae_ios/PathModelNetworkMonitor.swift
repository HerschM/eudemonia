import EudaeCore
import Foundation
import Network

/// `ModelNetworkMonitor` on `NWPathMonitor`: a satisfied path is a usable network, and `isExpensive`
/// (cellular or a personal hotspot) is the counterpart of Android's metered network, the one a
/// Wi-Fi-only download waits out. Until the first update the network counts as absent.
final class PathModelNetworkMonitor: ModelNetworkMonitor {
  private let monitor = NWPathMonitor()
  private let queue = DispatchQueue(label: "org.hashilabs.eudaemonia.model_network")
  private let lock = NSLock()
  private var path = ModelNetworkPath.none
  private var changeHandler: (() -> Void)?

  init() {
    monitor.pathUpdateHandler = { [weak self] path in self?.update(path) }
    monitor.start(queue: queue)
  }

  var current: ModelNetworkPath {
    lock.lock()
    defer { lock.unlock() }
    return path
  }

  var onChange: (() -> Void)? {
    get {
      lock.lock()
      defer { lock.unlock() }
      return changeHandler
    }
    set {
      lock.lock()
      changeHandler = newValue
      lock.unlock()
    }
  }

  private func update(_ newPath: NWPath) {
    let next = ModelNetworkPath(isSatisfied: newPath.status == .satisfied, isExpensive: newPath.isExpensive)
    lock.lock()
    let changed = next != path
    path = next
    let handler = changeHandler
    lock.unlock()
    if changed { handler?() }
  }
}
