import Darwin
import Foundation
import Transport

// Claude sends SIGTERM once the user has answered in its own window: from then on nothing may be printed.
for stop in [SIGTERM, SIGINT, SIGHUP] { signal(stop) { _ in _exit(0) } }
signal(SIGPIPE, SIG_IGN)

// `--agent <name>`, then a folder. Both can only be said on the command line, which a project's settings cannot reach.
var words = CommandLine.arguments.dropFirst()
let agent = words.first == "--agent" ? words.dropFirst().first : nil
if agent != nil { words = words.dropFirst(2) }
let helper = URL(filePath: Bundle.main.executablePath ?? CommandLine.arguments[0]).resolvingSymlinksInPath()
let run = HookRun(
    folder: words.first.map { SocketFolder(URL(filePath: $0)) } ?? .standard,
    requirementFile: helper.deletingLastPathComponent().appending(path: "requirement.txt"),
    environment: ProcessInfo.processInfo.environment,
    agent: agent
)
if let answer = run.answer(to: STDIN_FILENO) {
    // In one piece: a cut answer is no answer to an agent.
    _ = answer.withUnsafeBytes { write(STDOUT_FILENO, $0.baseAddress, $0.count) }
}
exit(0)
