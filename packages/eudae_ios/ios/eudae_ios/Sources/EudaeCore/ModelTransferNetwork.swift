import Foundation

/// The network as a model transfer sees it: whether there is a usable path at all, and whether it is
/// expensive (cellular or a personal hotspot; on iOS `NWPath.isExpensive`, Android's "metered").
public struct ModelNetworkPath: Equatable {
  public let isSatisfied: Bool
  public let isExpensive: Bool

  public init(isSatisfied: Bool, isExpensive: Bool) {
    self.isSatisfied = isSatisfied
    self.isExpensive = isExpensive
  }

  public static let none = ModelNetworkPath(isSatisfied: false, isExpensive: false)
}

/// The current network and its changes (on iOS an `NWPathMonitor`).
public protocol ModelNetworkMonitor: AnyObject {
  var current: ModelNetworkPath { get }
  /// Called on any queue whenever `current` changes.
  var onChange: (() -> Void)? { get set }
}

/// Whether a transfer may use the network now; the rule Android's `DownloadManager` applies to a
/// request made with `setAllowedOverMetered(!wifiOnly)`.
public enum ModelTransferNetworkRule {
  /// nil when the transfer may run; otherwise the `DownloadCodes.paused*` reason it waits for.
  public static func blockedReason(wifiOnly: Bool, path: ModelNetworkPath) -> Int? {
    if !path.isSatisfied { return DownloadCodes.pausedWaitingForNetwork }
    if wifiOnly && path.isExpensive { return DownloadCodes.pausedQueuedForWifi }
    return nil
  }
}
