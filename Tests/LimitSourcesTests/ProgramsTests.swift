import Foundation
@testable import Programs
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct ProgramCallTests {
    private let home: FakeHome
    init() throws { home = try FakeHome() }

    private func call(_ script: String, input: String? = nil, within limit: Duration = .seconds(20), until: (@Sendable (Data) -> Bool)? = nil) throws -> ProgramCall {
        try home.program("agent", script)
        return ProgramCall(home.folder.file("bin/agent"), ["one", "two words", ""], environment: ["HOME": home.url.path, "PATH": "/usr/bin:/bin"],
                           input: input.map { Data($0.utf8) }, within: limit, until: until)
    }

    private func answer(_ script: String, input: String? = nil, within limit: Duration = .seconds(20)) async throws -> String? {
        try await call(script, input: input, within: limit).answer().map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func isGivenItsWordsAnEmptyFolderAndNothingElse() async throws {
        let ours = open("/dev/null", O_RDONLY) // not closed on starting another program
        defer { close(ours) }
        let told = try #require(try await answer(#"pwd; ls -A | wc -l; echo "$#:$1:$2:$3:"; cat; env; echo complaint >&2; [ -e /dev/fd/\#(ours) ] && echo open"#
            + "; true"))
        let lines = told.split(separator: "\n").map(String.init)
        #expect(lines[0].contains("/notch-hub-") && !FileManager.default.fileExists(atPath: lines[0]), "gone afterwards")
        #expect(lines[1].trimmingCharacters(in: .whitespaces) == "0" && lines[2] == "3:one:two words::")
        #expect(!told.contains("complaint"))
        let names = Set(lines.dropFirst(3).compactMap { $0.contains("=") ? String($0.prefix { $0 != "=" }) : nil })
        #expect(names.isSubset(of: ["HOME", "PATH", "PWD", "SHLVL", "_", "OLDPWD"]), "\(names)")
        #expect(ours > 2 && lines.last != "open", "no other file of ours is open in it")
    }

    @Test func oneThatFailsOrIsNotThereTellsNothing() async throws {
        #expect(try await answer("echo well") == "well\n")
        #expect(try await answer("echo well; exit 1") == nil)
        #expect(try await answer("echo well; kill -9 $$") == nil)
        #expect(await ProgramCall(home.folder.file("nobody"), [], environment: [:], input: Data("x".utf8), within: .seconds(5)).answer() == nil)
        #expect(await ProgramCall(home.folder.file("nobody"), [], environment: [:], within: .seconds(5)).answer() == nil)
    }

    @Test func aLongAnswerIsReadWholeAndOneTooLongIsNone() async throws {
        #expect(try await answer("head -c 1000000 /dev/zero; printf end")?.count == 1_000_003)
        #expect(try await answer("head -c \(ProgramCall.mostPrinted) /dev/zero")?.count == ProgramCall.mostPrinted)
        #expect(try await answer("head -c \(ProgramCall.mostPrinted + 1) /dev/zero") == nil)
        let began = ContinuousClock.now
        #expect(try await answer("cat /dev/zero") == nil, "it would never end")
        #expect(began.duration(to: .now) < .seconds(10), "and is not waited for")
    }

    @Test func isWaitedForAlsoWhenItSaysNothing() async throws {
        #expect(try await answer("exec 1>&-; sleep 0.3") == "")
        #expect(try await answer("sleep 0.2; printf a; sleep 0.2; printf b") == "ab")
    }

    @Test func oneThatHangsIsEndedWithAllItHasStarted() async throws {
        let began = ContinuousClock.now
        #expect(try await answer(#"sleep 60 & echo $! > "$HOME/child"; echo said; wait"#, within: .milliseconds(700)) == nil)
        #expect(began.duration(to: .now) < .seconds(10))
        let child = try #require(home.read("child").flatMap { Int32($0.trimmingCharacters(in: .newlines)) })
        #expect(await eventually { !isRunning(child) })
    }

    @Test func whatItLeavesBehindNeitherHoldsUsNorGoesOn() async throws {
        let began = ContinuousClock.now
        #expect(try await answer(#"sleep 60 & echo $! > "$HOME/child"; echo said"#) == "said\n")
        #expect(began.duration(to: .now) < .seconds(10))
        let child = try #require(home.read("child").flatMap { Int32($0.trimmingCharacters(in: .newlines)) })
        #expect(await eventually { !isRunning(child) })
    }

    /// It is ended at the very moment at which it starts another: that one is not in the group's list yet when all in it are killed.
    @Test func whatItIsJustStartingIsEndedToo() async throws {
        try home.program("agent", "echo ready; sleep 60; true")
        for _ in 0..<60 {
            let child = try #require(ChildGroup(home.folder.file("bin/agent"), [], environment: [:], folder: home.url, input: nil))
            while child.printed.isEmpty { child.read(atMost: 100) }
            child.end()
            #expect(await eventually { killpg(child.id, 0) < 0 && errno == ESRCH }, "somebody is left")
            killpg(child.id, SIGKILL)
        }
    }

    @Test func aCancelledQuestionEndsTheProgram() async throws {
        let call = try call(#"echo $$ > "$HOME/pid"; sleep 60"#, within: .seconds(50)), began = ContinuousClock.now
        let asking = Task { await call.answer() }
        #expect(await eventually { home.read("pid")?.hasSuffix("\n") == true })
        asking.cancel()
        #expect(await asking.value == nil && began.duration(to: .now) < .seconds(10))
        let process = try #require(home.read("pid").flatMap { Int32($0.trimmingCharacters(in: .newlines)) })
        #expect(!isRunning(process))
        let late = Task { while !Task.isCancelled { await Task.yield() }; return await call.answer() }
        late.cancel()
        #expect(await late.value == nil && began.duration(to: .now) < .seconds(20), "a question that comes cancelled is not waited for")
    }

    @Test func isListenedToUntilItHasAnswered() async throws {
        let isDone: @Sendable (Data) -> Bool = { String(decoding: $0, as: UTF8.self).contains("two") }
        let talk = try call("read a; echo \"$a\"; read b; echo \"$b\"; sleep 60", input: "one\ntwo\n", until: isDone), began = ContinuousClock.now
        #expect(await talk.answer().map { String(decoding: $0, as: UTF8.self) } == "one\ntwo\n")
        #expect(began.duration(to: .now) < .seconds(10))
        #expect(await (try call("echo two", input: "", until: isDone)).answer() != nil)
        #expect(await (try call("echo one", input: "", until: isDone)).answer() == nil, "it ended without an answer")
        #expect(try await answer("exit 0", input: String(repeating: "x", count: 500_000)) == "", "one that does not listen does no harm")
        #expect(try await answer("sleep 60", input: String(repeating: "x", count: 500_000), within: .milliseconds(300)) == nil)
    }

    @Test func theEndOfAProgramIsHeardAlsoWhenItCameBeforeAnybodyListened() async throws {
        let events = try #require(ProgramEvents())
        let child = try #require(ChildGroup(URL(filePath: "/usr/bin/true"), [], environment: [:], folder: home.url, input: nil))
        try await Task.sleep(for: .milliseconds(300))
        events.watch(child)
        var last = events.next(until: .now + .seconds(5))
        while last == .printed { last = events.next(until: .now + .seconds(5)) } // that its output is closed
        #expect(last == .ended && child.end() == 0 && child.end() == 0)
        let silence = try #require(ProgramEvents())
        #expect(silence.next(until: .now + .milliseconds(50)) == .late && silence.next(until: .now - .seconds(1)) == .late)
    }

    @Test func manyAtOnceDoNotHoldEachOther() async throws {
        let call = try call("cat; echo done", input: nil)
        let answers = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<12 { group.addTask { await call.answer() == Data("done\n".utf8) } }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(answers.count == 12 && answers.allSatisfy(\.self))
    }
}

struct LocalProgramsTests {
    @Test func findsAProgramInThePathThenInTheUsualPlaces() throws {
        let home = try FakeHome()
        func found(_ name: String = "agent") -> String? {
            home.programs().find(name)?.path.replacing(home.url.path + "/", with: "")
        }
        #expect(found() == nil)
        for place in [".nvm/versions/node/v9.1.0/bin", ".nvm/versions/node/v24.2.0/bin", ".npm-global/bin", ".local/bin", "bin"] {
            try home.program("agent", "", in: place)
            #expect(found() == place + "/agent")
        }
        try home.write("bin/plain", "")
        try home.make("bin/folder")
        #expect(found("plain") == nil && found("folder") == nil)
        let nowhere = URL(filePath: "/nowhere"), bin = home.folder.file("bin").path
        #expect(LocalPrograms(home: nowhere, environment: [:], places: [bin]).find("agent")?.path == bin + "/agent")
        let fromHere = String(repeating: "../", count: 40) + bin.dropFirst() // leads there from any folder
        #expect(FileManager.default.fileExists(atPath: fromHere + "/agent"))
        #expect(LocalPrograms(home: nowhere, environment: ["PATH": "\(fromHere):.:"], places: []).find("agent") == nil, "what a folder happens to hold is not started")
        #expect(LocalPrograms(home: URL(filePath: "/nowhere"), environment: [:], places: []).find("agent") == nil)
    }

    @Test func aProgramIsToldLittle() {
        let programs = LocalPrograms(home: URL(filePath: "/Users/me/", directoryHint: .isDirectory), environment: [
            "HOME": "/elsewhere", "PATH": "/x", "USER": "me", "HTTPS_PROXY": "p", "ANTHROPIC_API_KEY": "k", "CLAUDECODE": "1", "DO_NOT_TRACK": "1",
        ])
        let little = programs.environment(for: URL(filePath: "/opt/tools/agent"))
        #expect(little == ["HOME": "/Users/me", "USER": "me", "HTTPS_PROXY": "p", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/tools"])
        #expect(programs.environment(for: URL(filePath: "/a"), keeping: ["DO_NOT_TRACK"])["DO_NOT_TRACK"] == "1")
    }
}
