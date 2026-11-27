import Foundation

public final class FeedDeskNetworkProtocol: URLProtocol, @unchecked Sendable {
    private static let handledKey = "com.feeddesk.sdk.network-capture"
    private static let recorderStorage = Locked<ContextRecorder?>(nil)

    package static var recorder: ContextRecorder? {
        get { recorderStorage.value }
        set { recorderStorage.withLock { $0 = newValue } }
    }

    private let state = Locked(LoadingState())

    private struct LoadingState {
        var session: URLSession?
        var startedAt = Date()
        var response: HTTPURLResponse?
    }

    override public class func canInit(with request: URLRequest) -> Bool {
        guard let scheme = request.url?.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return false
        }
        return URLProtocol.property(forKey: handledKey, in: request) == nil
    }

    override public class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override public func startLoading() {
        guard let mutable = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        URLProtocol.setProperty(true, forKey: Self.handledKey, in: mutable)
        let forwarder = NetworkForwarder(owner: self)
        let session = URLSession(configuration: .default, delegate: forwarder, delegateQueue: nil)
        state.withLock {
            $0.session = session
            $0.startedAt = Date()
        }
        session.dataTask(with: mutable as URLRequest).resume()
    }

    override public func stopLoading() {
        let session = state.withLock { state -> URLSession? in
            defer { state.session = nil }
            return state.session
        }
        session?.invalidateAndCancel()
    }

    fileprivate func forward(response: URLResponse) {
        state.withLock { $0.response = response as? HTTPURLResponse }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }

    fileprivate func forward(data: Data) {
        client?.urlProtocol(self, didLoad: data)
    }

    fileprivate func finish(error: Error?) {
        let (startedAt, response, session) = state.withLock { state -> (Date, HTTPURLResponse?, URLSession?) in
            defer { state.session = nil }
            return (state.startedAt, state.response, state.session)
        }
        Self.recorder?.recordNetwork(
            method: request.httpMethod ?? "GET",
            url: request.url,
            status: response?.statusCode,
            duration: Date().timeIntervalSince(startedAt),
            error: error?.localizedDescription
        )
        if let error {
            client?.urlProtocol(self, didFailWithError: error)
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }
        session?.finishTasksAndInvalidate()
    }
}

private final class NetworkForwarder: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private weak var owner: FeedDeskNetworkProtocol?

    init(owner: FeedDeskNetworkProtocol) {
        self.owner = owner
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        owner?.forward(response: response)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        owner?.forward(data: data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        owner?.finish(error: error)
    }
}
