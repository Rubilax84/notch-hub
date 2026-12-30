import LoadCore
@testable import MacLoad
import Testing

private func process(
    _ id: Int32, _ command: String = "tool", parent: Int32 = 1, session: Int32 = 1, time: Double = 1, children: Double = 0, start: UInt64 = 1, owner: Int32? = nil, memory: UInt64 = 0
) -> ProcessFacts {
    ProcessFacts(id: id, start: start, parent: parent, owner: owner, session: session, command: command, time: time, childTime: children, memory: memory)
}

struct JobTreeTests {
    private func root(of id: Int32, in facts: [ProcessFacts]) -> Int32 { JobTree(facts).root(of: facts.first { $0.id == id }!).id }

    @Test func anAppIsOneJobWithItsHelpers() {
        let facts = [process(10, "Chrome"), process(11, "Helper", parent: 10), process(12, "Helper", parent: 11), process(20, "Mail")]
        #expect([10, 11, 12, 20].map { root(of: $0, in: facts) } == [10, 10, 10, 20])
    }

    @Test func aHelperRunByMacOSBelongsToItsApp() {
        let facts = [process(10, "Safari"), process(30, "WebContent", session: 30, owner: 10), process(31, "WebContent", session: 31, owner: 99)]
        #expect(root(of: 30, in: facts) == 10)
        #expect(root(of: 31, in: facts) == 31, "its app is gone")
    }

    @Test func aCommandInATerminalIsAJobOfItsOwn() {
        let facts = [
            process(10, "Terminal"), process(40, "login", parent: 10, session: 40), process(41, "-zsh", parent: 40, session: 40),
            process(42, "make", parent: 41, session: 40), process(43, "sh", parent: 42, session: 40), process(44, "clang", parent: 43, session: 40),
            process(45, "sh", parent: 42, session: 40), process(46, "vim", parent: 41, session: 40),
        ]
        #expect(root(of: 44, in: facts) == 42 && root(of: 42, in: facts) == 42 && root(of: 46, in: facts) == 46)
        #expect(root(of: 41, in: facts) == 41, "a shell that works itself is named itself")
        #expect(root(of: 10, in: facts) == 10)
    }

    @Test func whatOnlyStartsAnotherStandsInForIt() {
        let quiet = [process(50, "disclaimer", session: 50, time: 0.01), process(51, "claude", parent: 50, session: 50)]
        #expect(root(of: 51, in: quiet) == 51)
        let busy = [process(50, "npm", session: 50, time: 0.3), process(51, "node", parent: 50, session: 50)]
        #expect(root(of: 51, in: busy) == 50)
        let two = [process(50, "make", session: 50, time: 0.01), process(51, "cc", parent: 50, session: 50), process(52, "cc", parent: 50, session: 50)]
        #expect(root(of: 51, in: two) == 50)
    }

    @Test func theLargestIsAJobWithAllItStarted() throws {
        let facts = [process(10, "Chrome", memory: 3), process(11, "Helper", parent: 10, memory: 4), process(20, "node", memory: 6), process(30, "idle")]
        let largest = try #require(JobTree(facts).largest())
        #expect(largest.root.id == 10 && largest.memory == 7)
        #expect(JobTree([process(20, memory: 5), process(10, memory: 5)]).largest()?.root.id == 10, "always the same one")
        #expect(JobTree([process(10)]).largest() == nil && JobTree([]).largest() == nil)
    }

    @Test func aCircleOfUsedIdsEnds() {
        let facts = [process(60, parent: 61), process(61, parent: 60)]
        #expect(root(of: 60, in: facts) == 61)
    }
}

struct JobMeterTests {
    private func meter(_ facts: [[ProcessFacts]?], allTime: [Double?] = [nil], cores: Int = 10) -> JobMeter {
        let processes = Script(facts), times = Script(allTime)
        return JobMeter(cores: cores, reader: .init(processes: processes.next, allTime: times.next, name: { $0.command }, project: { $0.id == 10 ? "shop" : nil }))
    }

    private func jobs(_ facts: [[ProcessFacts]?], allTime: [Double?] = [nil], at times: [Double]) -> [[String]?] {
        var meter = meter(facts, allTime: allTime)
        return meter.samples(at: times).map { $0.jobs.value?.map { "\($0.name) \(($0.share * 100).rounded() / 100)" } }
    }

    @Test func aJobCountsWithAllItStarted() {
        var meter = meter([
            [process(10, "swift", time: 1), process(11, "xctest", parent: 10, time: 1)],
            [process(10, "swift", time: 1.5), process(11, "xctest", parent: 10, time: 2), process(12, "sips", parent: 11, time: 0.5)],
        ])
        let samples = meter.samples(at: [0, 1])
        #expect(samples[0].jobs == .pending)
        #expect(samples[1].jobs == .known([Job(id: .init(process: 10, start: 1), name: "swift", project: "shop", share: 2)]))
    }

    @Test func whoHasTheMostMemoryIsKnownAtTheFirstLook() {
        var meter = meter([[process(10, "node", memory: 5), process(11, "esbuild", parent: 10, memory: 2), process(20, "Mail", memory: 6)], [process(20, "Mail", memory: 6)], nil, [process(20, "Mail")]])
        #expect(meter.samples(at: [0, 1, 2, 3]).map(\.memoryHolder) == [
            .known(MemoryHolder(name: "node", project: "shop", bytes: 7)), .known(MemoryHolder(name: "Mail", bytes: 6)), .missing, .missing,
        ])
    }

    @Test func aChildThatEndsIsNotCountedTwice() {
        let before = [process(10, "make", time: 1), process(11, "cc", parent: 10, time: 5), process(12, "as", parent: 11, time: 3)]
        // One more second of `cc`, then both are over and their nine seconds are the parent's.
        #expect(jobs([before, [process(10, "make", time: 1, children: 9)]], at: [0, 1]) == [nil, ["make 1.0"]])
        // Four of its five seconds came from a child of its own that had ended before.
        #expect(jobs([[process(10, "make", time: 1), process(11, "cc", parent: 10, time: 1, children: 4)], [process(10, "make", time: 1, children: 5)]], at: [0, 1]) == [nil, []])
        // Over, and not yet taken notice of: it is still in the list, and its time is not the parent's.
        let two = [before[0], before[1]]
        #expect(jobs([two, two, [process(10, "make", time: 1, children: 6)]], at: [0, 1, 2])[2] == ["make 1.0"])
        // Its parent took no notice of it, so the time is nobody's: less than nothing is nothing.
        #expect(jobs([before, [process(10, "make", time: 1.2)]], at: [0, 1]) == [nil, []])
    }

    @Test func aChildOfAnotherJobLeavesOnlyItsLastSecond() {
        let shell = process(20, "zsh", session: 20), build = process(21, "swift", parent: 20, session: 21, time: 500)
        #expect(jobs([[shell, build], [process(20, "zsh", session: 20, children: 500.5)]], at: [0, 1]) == [nil, ["zsh 0.5"]])
    }

    @Test func anIdThatIsUsedAgainIsAnotherProcess() {
        #expect(jobs([[process(10, "old", time: 90, start: 1)], [process(10, "new", time: 0.5, start: 2)]], at: [0, 1]) == [nil, ["new 0.5"]])
        #expect(jobs([[process(10, "old", time: 0)], [process(10, "old", time: 1)], [process(10, "new", time: 0.5, start: 2)]], at: [0, 1, 2])[2] == ["new 0.5"])
    }

    @Test func theRestIsTheSystems() {
        #expect(jobs([[process(10, "app", time: 1)], [process(10, "app", time: 2)]], allTime: [100, 104], at: [0, 1]) == [nil, ["macOS and others 3.0", "app 1.0"]])
        #expect(jobs([[process(10, "app", time: 1)], [process(10, "app", time: 2)]], allTime: [100, 100.5], at: [0, 1]) == [nil, ["app 1.0"]], "never less than nothing")
        #expect(jobs([[process(10, "app", time: 1)], [process(10, "app", time: 2)]], allTime: [nil, 104], at: [0, 1]) == [nil, ["app 1.0"]])
        #expect(jobs([[process(10, "app", time: 1)], [process(10, "app", time: 2)]], allTime: [100, nil], at: [0, 1]) == [nil, ["app 1.0"]])
    }

    @Test func theThreeHeaviestAreShown() {
        let ids: [Int32] = [10, 20, 30, 40, 50], gains = [0.1, 0.4, 0.004, 0.3, 0.2]
        let after = zip(ids, gains).map { process($0, "p\($0)", time: 1 + $1) }
        #expect(jobs([ids.map { process($0, "p\($0)") }, after], at: [0, 1])[1] == ["p20 0.4", "p40 0.3", "p50 0.2"])
        for time in [1.004, 1.049] { #expect(jobs([[process(10)], [process(10, time: time)]], at: [0, 1])[1] == [], "it would read 0.0") }
        #expect(jobs([[process(10)], [process(10, time: 1.06)]], at: [0, 1])[1]?.count == 1)
        let equal = ids.map { process($0, "p\($0)", time: 2) }
        #expect(jobs([ids.map { process($0, "p\($0)") }, equal], at: [0, 1])[1] == ["p10 1.0", "p20 1.0", "p30 1.0"], "always in the same order")
    }

    @Test func aNewSecondCountsHalfSoThatTheListIsCalm() {
        #expect(jobs([[process(10, "a", time: 0)], [process(10, "a", time: 1)], [process(10, "a", time: 1)], [process(10, "a", time: 2)]], at: [0, 1, 2, 3])
            == [nil, ["a 1.0"], ["a 0.5"], ["a 0.75"]])
        #expect(jobs([[process(10, "a", time: 0)], [process(10, "a", time: 1)], [], [process(11, "b", time: 1)]], at: [0, 1, 2, 3]) == [nil, ["a 1.0"], [], ["b 1.0"]])
    }

    @Test func aShareIsNeverMoreThanAllCores() {
        #expect(jobs([[process(10, "a", time: 0)], [process(10, "a", time: 500)]], at: [0, 1])[1] == ["a 10.0"])
    }

    @Test func aGapABrokenListOrNoTimeIsNoFigure() {
        let a = [process(10, "a", time: 0)], b = [process(10, "a", time: 1)], c = [process(10, "a", time: 2)]
        #expect(jobs([a, b, c], at: [0, 5.1, 6.1]) == [nil, nil, ["a 1.0"]])
        #expect(jobs([a, b], at: [1, 1]) == [nil, nil])
        var broken = meter([a, nil, b, c])
        #expect(broken.samples(at: [0, 1, 2, 3]).map(\.jobs.value?.count) == [nil, nil, nil, 1])
        var silent = meter([nil])
        #expect(silent.samples(at: [0])[0].jobs == .missing)
    }
}

struct JobNameTests {
    @Test(arguments: [
        ("/Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper", "Google Chrome"),
        ("/usr/bin/swift-test", "swift-test"), ("/Users/me/.local/share/claude/versions/2.1.358", "claude"), (nil, "claude"), ("", "claude"),
        ("/Applications/Xcode.app/Contents/MacOS/Xcode", "Xcode"), ("/Applications/iTerm.app/Contents/XPCServices/pidinfo.xpc/Contents/MacOS/pidinfo", "iTerm"),
        ("/Applications/Mail.app/Contents/PlugIns/Share.appex/Contents/MacOS/Share", "Mail"), ("/Applications/Notes.app/Contents/Library/LoginItems/Agent.app/Contents/MacOS/Agent", "Notes"),
        ("/opt/homebrew/Frameworks/Python.framework/Versions/3.15/Resources/Python.app/Contents/MacOS/Python", "Python"),
        ("/private/var/containers/Bundle/Application/1/Rocket.app/Rocket", "Rocket"),
    ])
    func aJobIsCalledAsPeopleCallIt(path: String?, expected: String) { #expect(JobNames.name(path: path, command: "claude") == expected) }

    /// To blame the app would be wrong: it may not even run.
    @Test(arguments: [
        ("Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-build", "swift-build"), ("Xcode.app/Contents/Developer/usr/bin/git", "git"),
        ("Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper", "swiftpm-testing-helper"),
        ("Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/Library/Xcode/Agents/xctest", "xctest"),
        ("Xcode.app/Contents/SharedFrameworks/SwiftBuild.framework/Versions/A/PlugIns/Service.bundle/Contents/MacOS/Service", "Service"),
        ("Visual Studio Code.app/Contents/Resources/app/node_modules/@vscode/ripgrep/bin/rg", "rg"), ("WebStorm.app/Contents/jbr/Contents/Home/bin/java", "java"),
        ("Docker.app/Contents/Resources/bin/docker", "docker"), ("OrbStack.app/Contents/MacOS/xbin/docker", "docker"), ("Postgres.app/Contents/Versions/18/bin/postgres", "postgres"),
        ("Studio.app/Contents/Frameworks/Python.framework/Versions/3.15/bin/python3.15", "python3.15"), ("iTerm.app/Contents/Resources/utilities/it2git", "it2git"),
        ("Xcode.app/Contents/Developer/Applications/Simulator.app/Contents/MacOS/Simulator", "Simulator"),
    ])
    func aToolThatLiesInsideAnAppIsCalledByItsOwnName(path: String, expected: String) {
        #expect(JobNames.name(path: "/Applications/" + path, command: "x") == expected)
    }

    @Test func theProjectIsTheNearestRepository() {
        var asked: [String] = []
        let repositories: Set = ["/Users/me/work/shop/.git", "/Users/me/.git", "/Users/me/Documents/notes/.git", "/.git"]
        let finder = ProjectFinder(home: "/Users/me") { asked.append($0); return repositories.contains($0) }
        #expect(finder.project(of: "/Users/me/work/shop/Sources/App") == "shop" && finder.project(of: "/Users/me/work/shop") == "shop")
        #expect(finder.project(of: "/Users/me/work") == nil && finder.project(of: "/Users/me") == nil && finder.project(of: "/") == nil && finder.project(of: nil) == nil)
        #expect(finder.project(of: "/private/tmp/x") == nil)
        asked = []
        for folder in ["/Users/me/Documents/notes", "/Users/me/Desktop", "/Users/me/Library/x", "/Volumes/disk/shop"] { #expect(finder.project(of: folder) == nil) }
        #expect(asked.isEmpty, "a look into these would make macOS ask the user")
        #expect(finder.project(of: "/Users/me/Documents-old/x") == nil)
        #expect(!asked.isEmpty)
    }
}
