@testable import CodexAdapter
import Foundation
import SystemWatch
import Testing
import TestSupport

/// The hub's own hooks as Codex starts them: each leads a group of processes, and waits for what it is to be told.
struct OwnHookTests {
    @Test(.timeLimit(.minutes(1)), arguments: ["notch-hook", "notch-hook-claude"]) func itIsTakenForNoCommand(name: String) async throws {
        let scratch = try ScratchFolder(), hook = scratch.file(name), shell = Process(), input = Pipe(), system = SystemProcessInspector()
        try FileManager.default.copyItem(at: Bundle(for: ScratchFolder.self).bundleURL.deletingLastPathComponent().appending(path: name), to: hook)
        try foreignRequirement.write(to: scratch.file("requirement.txt"), atomically: true, encoding: .utf8)
        shell.executableURL = URL(filePath: "/bin/sh")
        // It reads from a pipe that nobody writes into and that has no end. What another test starts at the same time may hold that of the shell open,
        // so the shell waits for a word and not for its end.
        shell.arguments = ["-c", "mkfifo \"$1/words\"; /usr/bin/perl -e 'setpgrp; exec @ARGV' \"$0\" \"$1\" <>\"$1/words\" & read line; kill $!", hook.path, scratch.url.path]
        shell.standardInput = input
        try shell.run()
        defer { try? input.fileHandleForWriting.write(contentsOf: Data("\n".utf8)) }
        let id = shell.processIdentifier
        #expect(await eventually(tries: 10_000) { system.latestCommand(of: id, besides: CodexLook.hooks) == nil && system.latestCommand(of: id, besides: []) != nil })
        // Until then it may have been perl, which came between the two looks above.
        #expect(await eventually { SystemPrograms(hub: 1_000_000).running(name).contains { system.parent(of: $0.id) == id } }, "the system keeps 16 letters of a name")
    }
}
