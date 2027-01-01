import Foundation
import Network
import Synchronization

/// A server on this Mac alone that gives one answer to everything, and remembers what it was asked as it came over the line.
final class SmallServer: Sendable {
    private struct Kept { var asked: [String] = [], lines: [NWConnection] = [] }

    private let listener: NWListener
    private let kept = Mutex(Kept())
    private let queue = DispatchQueue(label: "small server")

    var asked: [String] { kept.withLock { $0.asked } }
    var address: URL { URL(string: "http://127.0.0.1:\(listener.port!.rawValue)")! }

    /// `nil` never answers.
    init(_ status: Int?, _ body: String = "", headers: [String: String] = [:]) async throws {
        let settings = NWParameters.tcp
        settings.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: settings)
        let answer = status.map { status in
            let head = ["HTTP/1.1 \(status) Made Up", "Content-Length: \(body.utf8.count)", "Connection: close"] + headers.map { "\($0): \($1)" }
            return Data((head.joined(separator: "\r\n") + "\r\n\r\n" + body).utf8)
        }
        listener.newConnectionHandler = { [weak self] line in
            guard let self else { return line.cancel() }
            kept.withLock { $0.lines.append(line) }
            line.start(queue: queue)
            read(line, Data(), answer)
        }
        await withCheckedContinuation { ready in
            listener.stateUpdateHandler = { [listener] in
                guard case .ready = $0 else { return }
                listener.stateUpdateHandler = nil
                ready.resume()
            }
            listener.start(queue: queue)
        }
    }

    deinit {
        listener.cancel()
        kept.withLock { $0.lines }.forEach { $0.cancel() }
    }

    private func read(_ line: NWConnection, _ before: Data, _ answer: Data?) {
        line.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] piece, _, isOver, _ in
            guard let self, let piece, !isOver else { return }
            let all = before + piece, text = String(decoding: all, as: UTF8.self), parts = text.components(separatedBy: "\r\n\r\n")
            let length = text.firstMatch(of: /Content-Length: (\d+)/).flatMap { Int($0.1) } ?? 0
            guard parts.count > 1, parts[1].utf8.count >= length else { return read(line, all, answer) }
            kept.withLock { $0.asked.append(text) }
            if let answer { line.send(content: answer, completion: .contentProcessed { _ in line.cancel() }) }
        }
    }
}
