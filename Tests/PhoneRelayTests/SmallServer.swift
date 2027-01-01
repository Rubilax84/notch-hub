import Foundation
import Network
import Synchronization

/// A server on this Mac alone that gives one answer to everything, and remembers what it was asked as it came over the line.
final class SmallServer: Sendable {
    private struct Kept { var asked: [String] = [], lines: [NWConnection] = [], given = 0 }

    private let listener: NWListener
    private let kept = Mutex(Kept())
    private let queue = DispatchQueue(label: "small server")

    var asked: [String] { kept.withLock { $0.asked } }
    var address: URL { URL(string: "http://127.0.0.1:\(listener.port!.rawValue)")! }

    /// Bytes of bodies that have gone out.
    var given: Int { kept.withLock { $0.given } }

    enum End { case proper, never, floods }

    /// `nil` never answers. An `end` of another kind comes after a body that is whole: there is silence then, or more and more of it.
    init(_ status: Int?, _ body: String = "", headers: [String: String] = [:], end: End = .proper) async throws {
        let settings = NWParameters.tcp
        settings.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: settings)
        let answer = status.map { status in
            let head = ["HTTP/1.1 \(status) Made Up", "Connection: close"] + (end == .proper ? ["Content-Length: \(body.utf8.count)"] : []) + headers.map { "\($0): \($1)" }
            return Data((head.joined(separator: "\r\n") + "\r\n\r\n" + body).utf8)
        }
        listener.newConnectionHandler = { [weak self] line in
            guard let self else { return line.cancel() }
            kept.withLock { $0.lines.append(line) }
            line.start(queue: queue)
            read(line, Data(), answer, end)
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

    private func read(_ line: NWConnection, _ before: Data, _ answer: Data?, _ end: End) {
        line.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] piece, _, isOver, _ in
            guard let self, let piece, !isOver else { return }
            let all = before + piece, text = String(decoding: all, as: UTF8.self), parts = text.components(separatedBy: "\r\n\r\n")
            let length = text.firstMatch(of: /Content-Length: (\d+)/).flatMap { Int($0.1) } ?? 0
            guard parts.count > 1, parts[1].utf8.count >= length else { return read(line, all, answer, end) }
            kept.withLock { $0.asked.append(text) }
            guard let answer else { return }
            line.send(content: answer, completion: .contentProcessed { [weak self] _ in
                switch end {
                case .proper: line.cancel()
                case .never: return
                case .floods: self?.flood(line)
                }
            })
        }
    }

    private func flood(_ line: NWConnection) {
        let piece = Data(repeating: 0x20, count: 65_536)
        line.send(content: piece, completion: .contentProcessed { [weak self] error in
            guard error == nil else { return }
            self?.kept.withLock { $0.given += piece.count }
            self?.flood(line)
        })
    }
}
