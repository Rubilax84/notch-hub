import Foundation
import MachO
import Transport

// envai runs a copy of this from a folder of its own, so nothing can lie beside it: what the app has to be is in the program itself, put there
// by build-app.sh. Without that it asks nobody.
signal(SIGPIPE, SIG_IGN)

// Without envai nobody waits for the answer, and what the user is shown has to go: Ctrl+C at a start ends envai alone.
let envai = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .global())
envai.setEventHandler { @Sendable in exit(0) } // else it is taken for the main thread's, and the program crashes instead
envai.activate()

let arguments = CommandLine.arguments.dropFirst()
let run = AskRun(
    // envai gives no arguments. Only a test names another folder and another app.
    folder: SocketFolder(arguments.first.map { URL(filePath: $0) } ?? .applicationSupportDirectory.appending(path: "NotchHub/envai")),
    requirement: arguments.dropFirst().first ?? builtIn("__requirement")
)
if let answer = run.answer(to: .standardInput) { try? FileHandle.standardOutput.write(contentsOf: answer) }
exit(0)

/// A piece of text in the program's own file, where its signature covers it.
func builtIn(_ section: String) -> String? {
    var size: UInt = 0
    let header = #dsohandle.assumingMemoryBound(to: mach_header_64.self)
    guard let start = getsectiondata(header, "__TEXT", section, &size) else { return nil }
    return String(decoding: UnsafeBufferPointer(start: start, count: Int(size)), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}
