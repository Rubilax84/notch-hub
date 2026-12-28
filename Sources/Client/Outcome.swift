import Foundation
import Transport

/// What is printed, and how the program ends. A script goes on as ever, whether the hub is there or not.
struct Outcome: Equatable {
    var printed: String?
    var status: Int32 = 0

    /// `reply`: `nil` where no hub has answered.
    init(of command: Command, reply: Data?) {
        let words = reply.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        if command.wantsPress {
            // Only a button is printed, so that `$(notch-hub wait …)` is a button or nothing.
            if words?["status"] as? String == "pressed" { printed = words?["button"] as? String }
            status = printed == nil ? 1 : 0
        } else {
            printed = words.map { [$0["status"], $0["why"]].compactMap { $0 as? String }.joined(separator: ": ") } ?? "no hub"
        }
    }

    static func ask(_ command: Command, in folder: SocketFolder, trusting requirement: CodeRequirement?) -> Outcome {
        let limits = SocketClient.Limits(acknowledgement: .seconds(1), reply: command.patience)
        let reply = requirement.flatMap { try? SocketClient(in: folder, trusting: $0, limits: limits).ask(command.message) }
        return Outcome(of: command, reply: reply)
    }
}
