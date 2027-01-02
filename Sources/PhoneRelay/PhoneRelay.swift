import Foundation
import PhoneWords

/// The relay, by its routes: docs/phone.md. It is at the address that stands in the app, over https, or nowhere: a redirection is a failure.
public struct PhoneRelay: PhoneLine {
    /// Longer than the relay itself tries to reach Telegram.
    static let patience: TimeInterval = 45
    private static let longestName = 64
    /// In bytes. Nothing the relay says is nearly as long.
    private static let longestAnswer = 4096

    private let address: URL
    private let session: URLSession

    /// `nil` in an app that was built without an address: then nothing says a word of the phone.
    public init?(of app: Bundle = .main) { self.init(named: app.object(forInfoDictionaryKey: "NotchPhoneRelay") as? String) }

    init?(named text: String?) {
        guard let address = text.flatMap({ URL(string: $0) }), address.scheme == "https", address.host()?.isEmpty == false else { return nil }
        self.init(at: address)
    }

    init(at address: URL, patience: TimeInterval = Self.patience) {
        self.address = address
        session = URLSession(configuration: Self.settings(patience))
    }

    /// Nothing is kept of what is asked, and nothing told that is not needed.
    static func settings(_ patience: TimeInterval) -> URLSessionConfiguration {
        let settings = URLSessionConfiguration.ephemeral
        (settings.timeoutIntervalForRequest, settings.timeoutIntervalForResource) = (patience, patience)
        (settings.httpShouldSetCookies, settings.urlCache, settings.urlCredentialStorage) = (false, nil, nil)
        // Else it would tell the version of macOS and the languages of the user.
        settings.httpAdditionalHeaders = ["User-Agent": "NotchHub", "Accept-Language": "en"]
        return settings
    }

    public func offer() async throws(PhoneFailure) -> PhoneOffer {
        struct Made: Decodable { let secret: String, url: URL }
        let (status, body) = try await ask("POST", "link")
        if status == 429 { throw .busy }
        guard status == 200, let made = try? JSONDecoder().decode(Made.self, from: body), let secret = PhoneSecret(made.secret), Self.isLink(made.url) else { throw .refused }
        return PhoneOffer(secret: secret, address: made.url)
    }

    public func state(of secret: PhoneSecret) async throws(PhoneFailure) -> PhoneState {
        struct Told: Decodable { let state: String, name: String? }
        let (status, body) = try await ask("GET", "link", secret)
        if status == 401 { throw .notLinked }
        guard status == 200, let told = try? JSONDecoder().decode(Told.self, from: body) else { throw .refused }
        switch told.state {
        case "waiting": return .waiting
        case "connected": return .connected(name: told.name.map { String($0.unicodeScalars.prefix(Self.longestName)) })
        default: throw .refused
        }
    }

    public func remove(_ secret: PhoneSecret) async throws(PhoneFailure) {
        guard try await ask("DELETE", "link", secret).status == 204 else { throw .refused }
    }

    public func send(_ message: PhoneMessage, by secret: PhoneSecret) async throws(PhoneFailure) {
        struct Refusal: Decodable { let why: String }
        guard let event = try? JSONEncoder().encode(Event(message)) else { throw .refused }
        let (status, body) = try await ask("POST", "event", secret, event)
        switch status {
        case 200: return
        case 401: throw .notLinked
        case 410: throw .blocked
        case 429:
            switch (try? JSONDecoder().decode(Refusal.self, from: body))?.why {
            case "soon": throw .soon
            case "day": throw .day
            case "busy": throw .busy
            default: throw .refused
            }
        default: throw .refused
        }
    }

    private func ask(_ method: String, _ route: String, _ secret: PhoneSecret? = nil, _ body: Data? = nil) async throws(PhoneFailure) -> (status: Int, body: Data) {
        var request = URLRequest(url: address.appending(path: "phone/\(route)", directoryHint: .notDirectory))
        (request.httpMethod, request.httpBody) = (method, body)
        if let secret { request.setValue("Bearer \(secret.text)", forHTTPHeaderField: "Authorization") }
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        // What the system says of a failure may name the address, so it goes no further.
        guard let (bytes, answer) = try? await session.bytes(for: request, delegate: NoRedirection()), let status = (answer as? HTTPURLResponse)?.statusCode else { throw .unreachable }
        return (status, await Self.body(bytes))
    }

    /// Nothing for one that breaks off or is too long, and nothing more of it is read: what the status says is so all the same.
    private static func body(_ bytes: URLSession.AsyncBytes) async -> Data {
        defer { bytes.task.cancel() }
        var body = Data()
        do { for try await byte in bytes.prefix(longestAnswer + 1) { body.append(byte) } } catch { return Data() }
        return body.count > longestAnswer ? Data() : body
    }

    /// It is opened on this Mac, so it can only be a link to a bot with a code.
    private static func isLink(_ address: URL) -> Bool { address.absoluteString.wholeMatch(of: /https:\/\/t\.me\/[A-Za-z0-9_]{1,64}\?start=[A-Za-z0-9_\-]{1,64}/) != nil }
}

/// The answer that wants to send us elsewhere is the answer.
private final class NoRedirection: NSObject, URLSessionTaskDelegate {
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest) async -> URLRequest? { nil }
}

/// A message as it goes over the line: relay/src/event.ts. What is not known is left out.
private struct Event: Encodable {
    let v = 1
    let kind: String
    var agent: String?
    var what: String?
    var why: String?
    var more: Int?
    /// What the others are. Without it they are agents.
    var rest: String?
    /// The name of the session. With it that of the project is not told.
    var chat: String?
    var project: String?
    /// What it asks.
    var question: String?

    init(_ message: PhoneMessage) {
        switch message.fact.thing {
        case .agent(let agent, .waits(let what)): (kind, self.agent, self.what) = ("waits", agent.rawValue, what?.rawValue)
        case .agent(let agent, .failed(let why)): (kind, self.agent, self.why) = ("failed", agent.rawValue, why?.rawValue)
        case .agent(let agent, .test): (kind, self.agent) = ("test", agent.rawValue)
        case .build: kind = "build"
        case .review: kind = "review"
        case .start(let agent): (kind, self.agent) = ("start", agent?.rawValue)
        }
        chat = message.fact.session?.words
        project = chat == nil ? message.fact.project?.words : nil
        question = message.fact.asked?.words
        if message.more > 0 { (more, rest) = (message.more, message.rest == .agents ? nil : message.rest.rawValue) }
    }
}
