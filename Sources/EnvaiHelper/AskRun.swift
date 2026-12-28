import Foundation
import Transport

/// Takes what envai hands to its asker to the app and brings back what is to be printed.
/// Any doubt gives `nil`: then nothing is printed, which envai takes for no answer.
struct AskRun {
    static let inputLimit = 1_000_000

    let folder: SocketFolder
    /// What the listening app has to be.
    let requirement: String?
    var limits = SocketClient.Limits()

    func answer(to input: FileHandle) -> Data? {
        guard let requirement = requirement.flatMap(CodeRequirement.init),
              // Half of a question must not be asked.
              let question = try? input.read(upToCount: Self.inputLimit + 1), !question.isEmpty, question.count <= Self.inputLimit
        else { return nil }
        return try? SocketClient(in: folder, trusting: requirement, limits: limits).ask(question)
    }
}
