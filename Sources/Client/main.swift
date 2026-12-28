import Foundation
import Transport

signal(SIGPIPE, SIG_IGN)

let words = Array(CommandLine.arguments.dropFirst())
if words.isEmpty || ["help", "--help", "-h"].contains(words[0]) {
    print(Command.help)
    exit(0)
}
do {
    let outcome = Outcome.ask(try Command(words), in: .clients, trusting: CodeRequirement(builtInto: #dsohandle))
    if let printed = outcome.printed { print(printed) }
    exit(outcome.status)
} catch {
    let text = (error as? Command.Wrong)?.text ?? "\(error)"
    try? FileHandle.standardError.write(contentsOf: Data("notch-hub: \(text)\n".utf8))
    exit(EX_USAGE)
}
