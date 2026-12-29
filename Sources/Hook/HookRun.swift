import Darwin
import Foundation
import Transport

/// Takes what an agent hands to a hook to the app and brings back what is to be printed.
/// Any doubt gives `nil`: then nothing is printed, and the agent's own dialog decides.
struct HookRun {
    static let inputLimit = 1_048_576
    /// Tells the app which login and which client is asking. Nothing else of the environment is sent.
#if TELLS_PATIENCE
    static let passedOn = ["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_ENTRYPOINT", Patience.label]
#else
    static let passedOn = ["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_ENTRYPOINT"]
#endif

    let folder: SocketFolder
    let requirementFile: URL
    let environment: [String: String]
    /// Who asks, `nil` for Claude.
    var agent: String?
    var limits = SocketClient.Limits()

    func answer(to input: Int32) -> Data? {
        guard let requirement = CodeRequirement(contentsOf: requirementFile), let body = readAll(input) else { return nil }
        var labels = environment.filter { Self.passedOn.contains($0.key) }
        labels["NOTCH_AGENT"] = agent
        let envelope = Envelope(body: body, labels: labels)
        guard let request = try? envelope.encoded() else { return nil }
        return try? SocketClient(in: folder, trusting: requirement, limits: limits).ask(request)
    }

    /// `nil` when there is nothing or too much: half of a request must not be asked about.
    private func readAll(_ input: Int32) -> Data? {
        var all = Data()
        var piece = [UInt8](repeating: 0, count: 65_536)
        while all.count <= Self.inputLimit {
            let count = read(input, &piece, piece.count)
            if count == 0 { return all.isEmpty ? nil : all }
            if count > 0 { all.append(contentsOf: piece.prefix(count)) } else if errno != EINTR { return nil }
        }
        return nil
    }
}
