import EudaeCore
import Foundation

/// `ModelHTTPFetcher` on an ordinary (foreground) `URLSession`: a streamed GET whose body arrives in
/// chunks the transfer writes straight to the part file. Redirects are not followed here: the 3xx
/// answer is handed on, so `ModelTransferEngine` applies Android's redirect rules. Nothing is cached
/// and no cookie is kept.
final class URLSessionModelFetcher: NSObject, ModelHTTPFetcher, URLSessionDataDelegate {
  private let lock = NSLock()
  private var eventsByTask: [Int: ModelHTTPEvents] = [:]
  private lazy var session: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = nil
    configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    configuration.httpCookieStorage = nil
    // A dead connection must end as a broken one, so the transfer pauses and retries.
    configuration.timeoutIntervalForRequest = 60
    configuration.waitsForConnectivity = false
    let queue = OperationQueue()
    queue.name = "org.hashilabs.eudaemonia.model_transfers"
    queue.maxConcurrentOperationCount = 1
    return URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
  }()

  func start(url: URL, headers: [String: String], allowsExpensiveNetwork: Bool, events: ModelHTTPEvents)
    -> ModelHTTPTask
  {
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.allowsExpensiveNetworkAccess = allowsExpensiveNetwork
    for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
    let task = session.dataTask(with: request)
    lock.lock()
    eventsByTask[task.taskIdentifier] = events
    lock.unlock()
    task.resume()
    return SessionTask(task)
  }

  private func events(_ task: URLSessionTask) -> ModelHTTPEvents? {
    lock.lock()
    defer { lock.unlock() }
    return eventsByTask[task.taskIdentifier]
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    // Refused: the redirect itself arrives as the response.
    completionHandler(nil)
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    guard let http = response as? HTTPURLResponse, let events = events(dataTask) else {
      completionHandler(.cancel)
      return
    }
    var headers: [String: String] = [:]
    for (name, value) in http.allHeaderFields {
      if let name = name as? String { headers[name] = "\(value)" }
    }
    let wanted = events.didReceive(ModelHTTPResponse(statusCode: http.statusCode, headers: headers))
    completionHandler(wanted ? .allow : .cancel)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard let events = events(dataTask), events.didReceive(data) else {
      dataTask.cancel()
      return
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    lock.lock()
    let events = eventsByTask.removeValue(forKey: task.taskIdentifier)
    lock.unlock()
    guard let events else { return }
    if let error {
      events.didComplete((error as? URLError)?.code == .cancelled ? .cancelled : .network)
    } else {
      events.didComplete(nil)
    }
  }
}

private final class SessionTask: ModelHTTPTask {
  private let task: URLSessionTask

  init(_ task: URLSessionTask) {
    self.task = task
  }

  func cancel() {
    task.cancel()
  }
}
