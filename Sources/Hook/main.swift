import Darwin
import Foundation
import Transport

// Claude sends SIGTERM once the user has answered in its own window: from then on nothing may be printed.
for stop in [SIGTERM, SIGINT, SIGHUP] { signal(stop) { _ in _exit(0) } }
signal(SIGPIPE, SIG_IGN)

let helper = URL(filePath: Bundle.main.executablePath ?? CommandLine.arguments[0]).resolvingSymlinksInPath()
let run = HookRun(
    // Another folder can only be named on the command line, which a project's settings cannot reach.
    folder: CommandLine.arguments.count > 1 ? SocketFolder(URL(filePath: CommandLine.arguments[1])) : .standard,
    requirementFile: helper.deletingLastPathComponent().appending(path: "requirement.txt"),
    environment: ProcessInfo.processInfo.environment
)
if let answer = run.answer(to: STDIN_FILENO) {
    // In one piece: a cut answer is no answer to Claude.
    _ = answer.withUnsafeBytes { write(STDOUT_FILENO, $0.baseAddress, $0.count) }
}
exit(0)
