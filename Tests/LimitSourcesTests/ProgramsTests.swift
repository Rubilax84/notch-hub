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
        #expect(try await answer(#"sleep 60 & echo $! > "$HOME/child"; echo said; wait"#, within: .seconds(3)) == nil) // time enough to start on a busy Mac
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

    /// Each has left the group in which it was started, so that a signal to the group does not reach it, and the folder as well.
    @Test(arguments: ["setsid()", "setpgid(0, 0)"], ["hangs", "answers"])
    func whatHasLeftItsGroupIsEndedToo(leave: String, head: String) async throws {
        // The one that has left starts another by way of one that stays in the group and is ended first.
        try home.write("tree.pl", """
            use POSIX;
            sub note { open(my $file, '>>', "$ENV{HOME}/left"); print $file "$$\\n"; close $file; }
            unless (fork()) { chdir '/'; unless (fork()) { \(leave); note(); unless (fork()) { \(leave); note(); sleep 60; exit } sleep 60; exit } sleep 60; exit }
            sleep 0.01 until -e "$ENV{HOME}/left" && `wc -l < "$ENV{HOME}/left"` >= 2;
            sleep 60 if $ARGV[0] eq 'hangs';
            """)
        let answer = try await answer("exec 3>&1; /usr/bin/perl \"$HOME/tree.pl\" \(head) >/dev/null; echo said", within: .seconds(head == "hangs" ? 2 : 20))
        #expect(answer == (head == "hangs" ? nil : "said\n"))
        let left = try #require(home.read("left")).split(separator: "\n").compactMap { Int32($0) }
        #expect(left.count == 2)
        for process in left {
            #expect(await eventually { !isRunning(process) })
            kill(process, SIGKILL)
        }
    }

    /// Its head has ended before anybody looked, and with `wrapped` the one in between that has started it is gone as well.
    @Test(arguments: ["exec", "wrapped"])
    func whatHasLeftOneThatIsOverIsFoundOnce(start: String) async throws {
        try home.program("agent", (start == "exec" ? "exec " : "") + #"/usr/bin/perl -e 'use POSIX; unless (fork()) { setsid(); open(F, ">", "$ENV{HOME}/left"); print F "$$\n"; close F; sleep 60 }'"# + (start == "exec" ? "" : "\ntrue"))
        let folder = try ScratchFolder()
        let child = try #require(ChildGroup(home.folder.file("bin/agent"), [], environment: ["HOME": home.url.path], folder: folder.url, input: nil))
        #expect(await eventually { home.read("left")?.hasSuffix("\n") == true })
        try await Task.sleep(for: .milliseconds(200))
        let left = try #require(home.read("left").flatMap { Int32($0.trimmingCharacters(in: .newlines)) })
        defer { kill(left, SIGKILL) }
        var descendants = Descendants(of: child.id, in: folder.url)
        #expect(descendants.more().contains(left) && descendants.more() == [])
        #expect(child.end() == 0, "as it ended itself")
        #expect(await eventually { !isRunning(left) })
    }

    /// Only what it has started itself: another question goes on beside it.
    @Test func anotherQuestionIsLeftAlone() async throws {
        let slow = try home.sibling(#"/usr/bin/perl -e 'use POSIX; unless (fork()) { setsid(); sleep 1; open(F, ">", "$ENV{HOME}/done"); exit } wait' ; echo slow"#)
        async let other = slow.answer()
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await answer("echo quick") == "quick\n")
        #expect(await other == Data("slow\n".utf8) && home.read("done") != nil)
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

/// Whom a program is ended with, tried with invented processes: a mistake here must not reach a real one.
struct KinshipTests {
    /// The head is 100, started by 90, which is the hub. The id of a process is a tenth of its number.
    private func newcomers(_ all: [(own: UInt64, starter: UInt64)], bound: Set<pid_t> = [], _ kinship: inout Kinship) -> [pid_t] {
        kinship.newcomers(among: all.map { ProcessOrigin(id: pid_t($0.own / 10), own: $0.own, starter: $0.starter) }) { bound.contains($0.id) }
    }

    @Test func whoeverWasStartedByItOrByThoseBelongsToIt() {
        var kinship = Kinship(of: 100)
        #expect(newcomers([(130, 120), (100, 90), (110, 100), (120, 110)], &kinship) == [11, 12, 13], "in whatever order they are told")
        #expect(newcomers([(110, 100), (130, 120), (140, 120)], &kinship) == [14], "each once, also when the one in between is gone")
    }

    @Test func strangersDoNot() {
        var kinship = Kinship(of: 100)
        #expect(newcomers([(10, 1), (90, 10), (110, 90), (120, 1), (130, 110), (140, 0)], &kinship) == [])
    }

    @Test func whoeverIsInItsGroupOrFolderBelongsToIt() {
        var kinship = Kinship(of: 100)
        #expect(newcomers([(120, 1), (130, 120), (140, 1)], bound: [12], &kinship) == [12, 13])
    }

    /// Even if all processes of the Mac were said to be bound to it.
    @Test func whoeverWasThereBeforeItIsNeverTold() {
        var kinship = Kinship(of: 100)
        #expect(newcomers([(10, 0), (90, 10), (95, 100), (100, 90), (110, 1)], bound: [1, 9, 10, 11], &kinship) == [11])
    }
}

struct LocalProgramsTests {
    @Test func findsAProgramInThePathThenInTheUsualPlaces() throws {
        let home = try FakeHome()
        func found(_ name: String = "agent") -> String? {
            home.programs().find(name)?.path.replacing(home.url.path + "/", with: "")
        }
        #expect(found() == nil)
        // From the last to the first. The new ones stand before the older in this list: none of them may take the place of one that was found so far.
        let later = [
            ".nix-profile/bin", ".fnm/aliases/default/bin", ".local/share/fnm/aliases/default/bin", "Library/Application Support/fnm/aliases/default/bin", ".asdf/shims",
            ".local/share/mise/shims", ".yarn/bin", ".local/share/pnpm", "Library/pnpm/bin", "Library/pnpm",
        ]
        for place in later + [".nvm/versions/node/v9.1.0/bin", ".nvm/versions/node/v24.2.0/bin", ".npm-global/bin", ".local/bin", "bin"] {
            try home.program("agent", "", in: place)
            #expect(found() == place + "/agent")
        }
        try home.write("bin/plain", "")
        try home.make("bin/folder")
        #expect(found("plain") == nil && found("folder") == nil)
        try home.program("private", "", in: ".tool/local")
        #expect(found("private") == nil && home.programs().find("private", orIn: ".tool/local") != nil)
        try home.program("agent", "", in: ".tool/local")
        #expect(home.programs().find("agent", orIn: ".tool/local")?.path.hasSuffix("/bin/agent") == true, "the last of all")
        let nowhere = URL(filePath: "/nowhere"), bin = home.folder.file("bin").path
        #expect(LocalPrograms(home: nowhere, environment: [:], places: [bin]).find("agent")?.path == bin + "/agent")
        let fromHere = String(repeating: "../", count: 40) + bin.dropFirst() // leads there from any folder
        #expect(FileManager.default.fileExists(atPath: fromHere + "/agent"))
        #expect(LocalPrograms(home: nowhere, environment: ["PATH": "\(fromHere):.:"], places: []).find("agent") == nil, "what a folder happens to hold is not started")
        #expect(LocalPrograms(home: URL(filePath: "/nowhere"), environment: [:], places: []).find("agent") == nil)
    }

    /// As one that `npm` has installed, with the `node` of another installer.
    @Test func whatAProgramIsWrittenForIsFoundInTheUsualPlaces() async throws {
        let home = try FakeHome()
        try home.program("kitten", #"echo "$2""#, in: ".local/share/mise/shims")
        try home.make(".npm-global/bin")
        try home.write(".npm-global/bin/agent", "#!/usr/bin/env kitten\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.folder.file(".npm-global/bin/agent").path)
        let programs = home.programs(), agent = try #require(programs.find("agent"))
        let path = programs.environment(for: agent)["PATH"]?.split(separator: ":") ?? []
        #expect(path.count { $0.contains(".npm-global/bin") } == 1, "\(path)")
        #expect(await ProgramCall(agent, ["mew"], environment: programs.environment(for: agent), within: .seconds(20)).answer() == Data("mew\n".utf8))
    }

    @Test func aProgramIsToldLittle() {
        let programs = LocalPrograms(home: URL(filePath: "/Users/me/", directoryHint: .isDirectory), environment: [
            "HOME": "/elsewhere", "PATH": "/x", "USER": "me", "HTTPS_PROXY": "p", "ANTHROPIC_API_KEY": "k", "CLAUDECODE": "1", "DO_NOT_TRACK": "1",
        ])
        var little = programs.environment(for: URL(filePath: "/opt/tools/agent"))
        let path = little.removeValue(forKey: "PATH")?.split(separator: ":").map(String.init) ?? []
        #expect(little == ["HOME": "/Users/me", "USER": "me", "HTTPS_PROXY": "p"])
        #expect(path.prefix(6) == ["/usr/bin", "/bin", "/usr/sbin", "/sbin", "/opt/tools", "/Users/me/.local/bin"], "the system's own first, then what lies beside it")
        #expect(!path.contains("/x") && path.contains("/opt/homebrew/bin") && path.contains("/Users/me/.asdf/shims") && path.contains("/nix/var/nix/profiles/default/bin"))
        let beside = programs.environment(for: URL(filePath: "/opt/homebrew/bin/agent"))["PATH"]?.split(separator: ":") ?? []
        #expect(beside[4] == "/opt/homebrew/bin" && Set(beside).count == beside.count)
        #expect(programs.environment(for: URL(filePath: "/a"), keeping: ["DO_NOT_TRACK"])["DO_NOT_TRACK"] == "1")
    }
}
