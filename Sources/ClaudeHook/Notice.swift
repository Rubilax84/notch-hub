import Foundation
import Transport

/// What the app is told and does not answer.
struct Notice {
    /// The app takes it in or it does not: nobody waits to hear more.
    static let limits = SocketClient.Limits(reply: .zero)

    /// By the word of the plugin's line, what is left of the input. `nil` for a line that brings a request.
    private static let kinds: [String: @Sendable (Data) -> Data?] = [
        "--stopped": { StopWord($0)?.message },
        "--interrupted": { InterruptWord($0)?.message },
        "--asked": { NextStepWord($0)?.message },
        "--mode": { ModeWord($0)?.message },
    ]

    private let read: @Sendable (Data) -> Data?

    /// Takes its word off `words`.
    init?(from words: inout ArraySlice<String>) {
        guard let read = words.first.flatMap({ Self.kinds[$0] }) else { return nil }
        self.read = read
        words = words.dropFirst()
    }

    /// Unlike a request it is in no `Envelope`, so an app that does not know it takes it for nothing. Returns as soon as it is read, or at once where nobody listens.
    func send(_ input: Data, to folder: SocketFolder, requirementFile: URL) {
        guard let message = read(input), let requirement = CodeRequirement(contentsOf: requirementFile) else { return }
        _ = try? SocketClient(in: folder, trusting: requirement, limits: Self.limits).ask(message)
    }
}
