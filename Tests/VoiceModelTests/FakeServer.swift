import Foundation
import Synchronization

/// A place on the network that is none: what a session asks for is answered here. Each test has an address of its own.
final class FakeServer: URLProtocol, @unchecked Sendable {
    struct Answer: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var pieces: [Data] = []
        /// Whether it ends, goes on for ever, or breaks off.
        var end = End.whole
        enum End { case whole, never, broken }
    }

    private static let answers = Mutex<[String: Answer]>([:])
    private static let asked = Mutex<[URLRequest]>([])

    /// The folder in which the file lies, and the settings of a session that finds it.
    static func place(_ answer: Answer) -> (source: URL, settings: URLSessionConfiguration) {
        let host = UUID().uuidString.lowercased() + ".test"
        answers.withLock { $0[host] = answer }
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [FakeServer.self]
        return (URL(string: "https://\(host)/voice/")!, settings)
    }

    static func requests(to source: URL) -> [URLRequest] { asked.withLock { $0.filter { $0.url?.host() == source.host() } } }

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.asked.withLock { $0.append(request) }
        guard let url = request.url, let answer = Self.answers.withLock({ $0[url.host() ?? ""] }),
              let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers) else { return }
        if let place = answer.headers["Location"].flatMap({ URL(string: $0) }) {
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: place), redirectResponse: response)
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        answer.pieces.forEach { client?.urlProtocol(self, didLoad: $0) }
        switch answer.end {
        case .whole: client?.urlProtocolDidFinishLoading(self)
        case .broken: client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
        case .never: break
        }
    }

    override func stopLoading() {}
}
