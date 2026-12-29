import Darwin
import Foundation
import Transport

// `notch-hook` as Claude has it. Codex runs that of Sources/Hook, which has to stay the same byte for byte: docs/connect.md.

// Claude sends SIGTERM once the user has answered in its own window: from then on nothing may be printed.
for stop in [SIGTERM, SIGINT, SIGHUP] { signal(stop) { _ in _exit(0) } }
signal(SIGPIPE, SIG_IGN)

// `--stopped`, or how long to wait, then a folder. All of it can only be said on the command line, which a project's settings cannot reach.
var words = CommandLine.arguments.dropFirst()
let tellsStop = words.first == "--stopped"
if tellsStop { words = words.dropFirst() }
let patience = Patience(from: &words)
let helper = URL(filePath: Bundle.main.executablePath ?? CommandLine.arguments[0]).resolvingSymlinksInPath()
let folder = words.first.map { SocketFolder(URL(filePath: $0)) } ?? .standard
let requirementFile = helper.deletingLastPathComponent().appending(path: "requirement.txt")
if tellsStop {
    (try? FileHandle.standardInput.read(upToCount: HookRun.inputLimit)).flatMap { StopWord($0) }?.send(to: folder, requirementFile: requirementFile)
    exit(0)
}
let run = HookRun(
    folder: folder,
    requirementFile: requirementFile,
    environment: patience.told(in: ProcessInfo.processInfo.environment),
    limits: SocketClient.Limits(reply: patience.limit(or: SocketClient.Limits().reply))
)
if let answer = run.answer(to: STDIN_FILENO) {
    // In one piece: a cut answer is no answer to an agent.
    _ = answer.withUnsafeBytes { write(STDOUT_FILENO, $0.baseAddress, $0.count) }
}
exit(0)
