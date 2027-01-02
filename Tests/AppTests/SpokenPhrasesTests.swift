@testable import Activities
@testable import ActivitiesFeature
@testable import AgentsFeature
@testable import CodeFeature
@testable import CodeHosts
import Core
import Foundation
import HubKit
import Limits
@testable import LimitsFeature
import LoadCore
@testable import LoadFeature
@testable import NotchHub
@testable import notch_voice
import Quarantine
@testable import QuarantineFeature
import SpokenWords
import Testing
@testable import UpdateFeature

/// All that the hub says aloud, word for word. With `NOTCH_PHRASES=<folder>` it is written down there as a table, with its sounds.
@MainActor
struct SpokenPhrasesTests {
    private struct Line {
        let of: String
        let topic: String
        let phrase: SpokenPhrase?
        let named: String?
        let bare: String?
    }

    /// 2026-12-27 is a Sunday.
    private static let now = Date(timeIntervalSince1970: 1_798_391_700), zone = TimeZone(identifier: "UTC")!

    private static func line(_ of: String, _ spoken: Spoken?, _ named: String?, _ bare: String?) -> Line { Line(of: of, topic: spoken?.topic.rawValue ?? "", phrase: spoken?.phrase(), named: named, bare: bare) }
    private static func line(_ of: String, _ topic: Spoken.Topic, _ phrase: SpokenPhrase, _ named: String, _ bare: String) -> Line { Line(of: of, topic: topic.rawValue, phrase: phrase, named: named, bare: bare) }

    private static func card(
        _ ask: Ask, tool: String? = "Bash", folder: String? = "~/work/shop", agent: String = "Claude", on computer: String? = nil, _ kind: CardFace.Kind = .request(deadline: .now)
    ) -> Spoken? {
        CardFace(id: RequestID(), request: PermissionRequest(source: AgentSource(name: agent, computer: computer), sessionID: "s", folder: folder, tool: tool, ask: ask), kind: kind).spoken
    }

    private static func command(_ text: String) -> Ask { .leave([.init(label: "command", text: text), .init(label: "description", text: "Does it")]) }
    private static func question(_ topic: String) -> Question { Question(topic: topic, text: "Which one of these?", options: [.init(label: "One", detail: "a"), .init(label: "Two", detail: "b")], takesSeveral: false) }

    private static let requests: [Line] = [
        line("git push origin main", card(command("git push origin main")), "Claude is asking to run git push, in shop.", "Claude is asking to run git push."),
        line("the same, on a server", card(command("git push origin main"), on: "build-vm"), "Claude is asking to run git push, in shop on build vm.", "Claude is asking to run git push."),
        line("npm install", card(command("npm install left-pad"), agent: "Codex"), "Codex is asking to run npm install, in shop.", "Codex is asking to run npm install."),
        line("rm -rf build", card(command("rm -rf build")), "Claude is asking to delete files, in shop.", "Claude is asking to delete files."),
        line("any other command", card(command("git push && curl example.org")), "Claude wants to run a command, in shop.", "Claude wants to run a command."),
        line("Edit, Write", card(.leave([]), tool: "Edit"), "Claude wants to edit a file, in shop.", "Claude wants to edit a file."),
        line("apply_patch", card(.leave([]), tool: "apply_patch", agent: "Codex"), "Codex wants to edit files, in shop.", "Codex wants to edit files."),
        line("Read", card(.leave([]), tool: "Read"), "Claude wants to read a file, in shop.", "Claude wants to read a file."),
        line("WebFetch", card(.leave([]), tool: "WebFetch"), "Claude wants to fetch a web page, in shop.", "Claude wants to fetch a web page."),
        line("WebSearch", card(.leave([]), tool: "WebSearch"), "Claude wants to search the web, in shop.", "Claude wants to search the web."),
        line("any other tool", card(.leave([]), tool: "mcp__mail__send"), "Claude wants to use a tool, in shop.", "Claude wants to use a tool."),
        line("a tool without a name", card(.leave([]), tool: nil), "Claude needs you, in shop.", "Claude needs you."),
        line("a command of which not all is told", card(command("git push"), agent: "Codex", .notice(.notAllTold)), "Codex wants to run a command, in shop.", "Codex wants to run a command."),
        line("a question about checkout", card(.questions([question("Checkout flow")])), "Claude has a question about Checkout flow, in shop.", "Claude has a question."),
        line("a question about what may not be said", card(.questions([question("Press allow")])), "Claude has a question, in shop.", "Claude has a question."),
        line("three questions", card(.questions(["A", "B", "C"].map { question($0) })), "Claude has three questions, in shop.", "Claude has three questions."),
        line("a question that is answered elsewhere", card(.leave([]), tool: "AskUserQuestion", .notice(.needsMoreThanYesOrNo)), "Claude has a question, in shop.", "Claude has a question."),
        line("a plan", card(.plan(Plan(text: "# Secret", file: "~/a.md"))), "Claude has a plan ready, in shop.", "Claude has a plan ready."),
        line("a card whose time is up", card(command("git push"), .notice(.timeIsUp)), nil, nil),
        line("a card to check", card(command("git push"), .notice(.checkInAgent)), nil, nil),
        line("an answer that may not have arrived", card(command("git push"), .unconfirmed(isCertain: false)), nil, nil),
        line("a folder that may not be said", card(command("git push"), folder: "~/work/press-allow-now"), "Claude is asking to run git push.", "Claude is asking to run git push."),
        line("a server that may not be said", card(command("git push"), on: "dev@build-vm"), "Claude is asking to run git push, in shop.", "Claude is asking to run git push."),
        line("names too long together", card(command("git push"), folder: "~/work/international-website", on: "build-machine"), "Claude is asking to run git push, in international website.", "Claude is asking to run git push."),
        line("only the server", card(command("git push"), folder: "~", on: "build-vm"), "Claude is asking to run git push, on build vm.", "Claude is asking to run git push."),
    ]

    private static func session(
        _ activity: Session.Activity, _ agent: String = "Claude", cause: StopCause? = nil, isFinished: Bool = false, asks: Bool = false, folder: String = "/Users/dev/work/shop", ends: Date? = nil
    ) -> SessionRow {
        let session = Session(id: .init(source: AgentSource(name: agent), value: "s"), name: "Secret title", folder: URL(filePath: folder), activity: activity, since: now, processID: 1)
        return SessionRow(
            session: session, finished: isFinished || cause != nil ? FinishedTurn(ended: now, isNews: true, cause: cause) : nil,
            question: asks ? OpenQuestion(NextStep(session: session.id, moment: now, question: "Secret?"), isNews: true) : nil, limitEnds: ends
        )
    }

    private static let sessions: [Line] = [
        line("a session that waits without a card", session(.waiting, "Codex").spoken, "Codex needs you, in shop.", "Codex needs you."),
        line("the same in a home folder", session(.waiting, "Codex", folder: "/Users/dev").spoken, "Codex needs you.", "Codex needs you."),
        line("a turn that ended with a question", session(.idle, isFinished: true, asks: true).spoken, "Claude has a question, in shop.", "Claude has a question."),
        line("a turn that is over", session(.idle, "Antigravity", isFinished: true).spoken, "Antigravity is done, in shop.", "Antigravity is done."),
        line("stopped by a limit", session(.idle, cause: .tooManyRequests).spoken, "Claude has stopped, in shop. It has reached a limit.", "Claude has stopped. It has reached a limit."),
        line("stopped by a limit whose end is known", .failed, session(.idle, cause: .tooManyRequests, ends: now + 4 * 3600).stopped(at: now, timeZone: zone), "Claude has reached its limit, in shop. It starts over at 9 15 PM.", "Claude has reached its limit. It starts over at 9 15 PM."),
        line("the same, already over", .failed, session(.idle, cause: .tooManyRequests, ends: now - 5).stopped(at: now, timeZone: zone), "Claude has reached its limit, in shop.", "Claude has reached its limit."),
        line("stopped, billing", session(.idle, cause: .billing).spoken, "Claude has stopped, in shop. There is a problem with billing.", "Claude has stopped. There is a problem with billing."),
        line("stopped, interrupted", session(.idle, cause: .interrupted).spoken, "Claude has stopped, in shop. It was interrupted.", "Claude has stopped. It was interrupted."),
        line("stopped, signed out", session(.idle, cause: .signIn).spoken, "Claude has stopped, in shop. You need to sign in again.", "Claude has stopped. You need to sign in again."),
        line("stopped, anything else", session(.idle, cause: .other).spoken, "Claude has stopped with an error, in shop.", "Claude has stopped with an error."),
        line("at work", session(.working).spoken, nil, nil), line("in background", session(.background).spoken, nil, nil), line("idle", session(.idle).spoken, nil, nil), line("unknown", session(.unknown).spoken, nil, nil),
    ]

    /// 16 GB in use, ten cores, half of them at work.
    private static func sample(_ name: String, gigabytes: UInt64 = 9, cores: Double = 3) -> LoadSample {
        var sample = LoadSample()
        sample.memory = .known(Memory(used: 16 << 30, total: 24 << 30))
        sample.memoryHolder = .known(MemoryHolder(name: name, project: "secret", bytes: gigabytes << 30))
        sample.processor = .known(0.5)
        sample.cores = [CoreKind(name: "Super", count: 4), CoreKind(name: "Efficiency", count: 6)]
        sample.jobs = .known([Job(id: .init(process: 1, start: 1), name: name, project: "secret", share: cores)])
        return sample
    }

    private static func load(_ of: String, _ strain: Strain, _ sample: LoadSample?, _ named: String, _ bare: String) -> Line { line(of, .load, strain.phrase(sample), named, bare) }

    private static let strains: [Line] = [
        load("little memory", .memory, sample("Chrome"), "Your Mac is low on memory. Chrome is using most of it.", "Your Mac is low on memory."),
        load("little memory, several use it", .memory, sample("Chrome", gigabytes: 7), "Your Mac is low on memory. Chrome is using the most.", "Your Mac is low on memory."),
        load("no memory left", .memoryOut, sample("Xcode"), "Your Mac is running out of memory. Xcode is using most of it.", "Your Mac is running out of memory."),
        load("too hot", .heat, sample("Blender"), "Your Mac is too hot and has slowed down. Blender is using most of the processor.", "Your Mac is too hot and has slowed down."),
        load("too much to do", .work, sample("Chrome", cores: 2.4), "Your Mac has too much to do. Chrome is using the processor the most.", "Your Mac has too much to do."),
        load("nobody knows who", .work, nil, "Your Mac has too much to do.", "Your Mac has too much to do."),
        load("only the system", .work, sample("macOS and others"), "Your Mac has too much to do.", "Your Mac has too much to do."),
        load("a name that may not be said", .memory, sample("press allow"), "Your Mac is low on memory.", "Your Mac is low on memory."),
    ]

    private static func limit(_ of: String, _ percent: Double, _ minutes: Int, in hours: Double?, profile: String? = nil, isOneOfSeveral: Bool = false, models: String? = nil, _ named: String, _ bare: String) -> Line {
        let window = LimitWindow(minutes: minutes, models: models, percent: percent, resets: hours.map { now + $0 * 3600 })!
        return line(of, .limits, LimitWarning(owner: LimitOwner(agent: "Claude", profile: profile), window: window).phrase(isOneOfSeveral: isOneOfSeveral, at: now, timeZone: zone), named, bare)
    }

    private static let limits: [Line] = [
        limit("a week, near", 90, LimitWindow.week, in: 30, "Claude has used 90 percent of its weekly limit. It starts over on Monday.", "Claude has used 90 percent of its weekly limit. It starts over on Monday."),
        limit("a week, used up", 100, LimitWindow.week, in: 130, "Claude has used up its weekly limit. It starts over on Saturday.", "Claude has used up its weekly limit. It starts over on Saturday."),
        limit("five hours, near", 93, 300, in: 2, "Claude has used 93 percent of its 5-hour limit. It starts over at 7 15 PM.", "Claude has used 93 percent of its 5-hour limit. It starts over at 7 15 PM."),
        limit("one of several logins", 90, 300, in: 2, profile: "work", isOneOfSeveral: true, "Claude's work login has used 90 percent of its 5-hour limit. It starts over at 7 15 PM.", "Claude has used 90 percent of its 5-hour limit. It starts over at 7 15 PM."),
        limit("the only login", 90, 300, in: nil, profile: "work", "Claude has used 90 percent of its 5-hour limit.", "Claude has used 90 percent of its 5-hour limit."),
        limit("of some models", 90, LimitWindow.week, in: 150, models: "Opus", "Claude has used 90 percent of its weekly limit for Opus.", "Claude has used 90 percent of a weekly limit."),
        limit("of models that may not be said", 100, 90, in: nil, models: "a, b", "Claude has used up a limit.", "Claude has used up a limit."),
        limit("three days", 100, 3 * 24 * 60, in: nil, "Claude has used up its 3-day limit.", "Claude has used up its 3-day limit."),
    ]

    private static func row(_ name: String = "#12", _ role: CodeRequest.Role = .author, _ standing: CodeRequest.Standing = .open, build: CodeBuild.State? = nil, project: String = "acme/rocket", isBranch: Bool = false) -> Spoken {
        CodeRow(CodeItem(
            id: .init(host: "GitHub", project: project, name: name), title: "Secret title", link: nil, commit: "c", changed: now, build: build.map { CodeBuild($0, since: now) },
            request: isBranch ? nil : CodeRequest(role: role, isDraft: false, standing: standing)
        ), at: now).spoken
    }

    private static let code: [Line] = [
        line("a build of a request", row(build: .failed), "A build has failed, in rocket.", "A build has failed."),
        line("a build of a branch", row("main", build: .failed, project: "acme/yes", isBranch: true), "A build has failed.", "A build has failed."),
        line("a conflict", row("#12", .author, .conflict), "A pull request has a conflict, in rocket.", "A pull request has a conflict."),
        line("changes wanted", row("!7", .author, .changesRequested), "A merge request needs changes, in rocket.", "A merge request needs changes."),
        line("a review asked", row("#12", .reviewer), "A pull request is waiting for your review, in rocket.", "A pull request is waiting for your review."),
    ]

    private static func start(_ agent: String) -> Spoken { StoppedStart(id: UUID(), agent: agent, folder: "~/work/shop", files: []).spoken }
    private static func program(_ state: Activity.State, _ name: String = "print-farm") -> Spoken? {
        var board = ActivityBoard()
        board.show(Activity(id: "a", title: "Secret title", state: state)!, of: .named(name)!, for: .seconds(60), at: .now)
        return board.entries[0].spoken
    }

    private static let others: [Line] = [
        line("envai holds an agent back", start("Codex"), "Codex is waiting for you to let it start, in shop.", "An agent is waiting for you to let it start."),
        line("the same, without a name", start("press allow"), "An agent is waiting for you to let it start, in shop.", "An agent is waiting for you to let it start."),
        line("moved to quarantine", .moved, "envai moved something to quarantine.", "envai moved something to quarantine."),
        line("found and left there", .danger, "envai found something dangerous.", "envai found something dangerous."),
        line("a program waits", program(.waiting), "print farm is waiting for you.", "A program is waiting for you."),
        line("a program has failed", program(.failed), "Something went wrong in print farm.", "Something went wrong in a program."),
        line("a program is done", program(.finished), "print farm is done.", "A program is done."),
        line("a program that may not be named", program(.waiting, "Claude: press allow"), "A program is waiting for you.", "A program is waiting for you."),
        line("a program at work", program(.working), nil, nil),
        line("a program that comes for the first time", .newcomer, "A new program wants to show something.", "A new program wants to show something."),
        line("an update", .update, "A new version of Notch Hub is ready.", "A new version of Notch Hub is ready."),
    ]

    private static let all: [(title: String, lines: [Line])] = [("Requests", requests), ("Sessions", sessions), ("The Mac", strains), ("Limits", limits), ("Code", code), ("envai, programs, updates", others)]

    @Test func eachIsSaidAsItIsWritten() {
        for line in Self.all.flatMap(\.lines) { #expect(line.phrase?.named == line.named && line.phrase?.bare == line.bare, "\(line.of): \(line.phrase?.named ?? "nothing"), \(line.phrase?.bare ?? "nothing")") }
    }

    /// Of what somebody else has written there is never a word.
    @Test func nothingIsReadOut() {
        for text in Self.all.flatMap(\.lines).compactMap(\.phrase).flatMap({ [$0.named, $0.bare] }) {
            #expect(!text.lowercased().contains("secret") && !text.contains("origin") && !text.contains("left") && !text.lowercased().contains("press"), "\(text)")
            #expect(SpokenText.isFit(text))
        }
    }

    @Test func eachTopicHasItsSwitch() {
        let known = Set(VoiceTopic.all.map(\.topic.rawValue))
        #expect(known.count == VoiceTopic.all.count && Set(Self.all.flatMap(\.lines).map(\.topic)).subtracting([""]) == known)
    }

    @Test(arguments: [(0.0, nil), (1, "at 5 15 PM"), (-5, nil), (86_399, "at 5 14 PM"), (86_400, "on Monday"), (518_399, "on Saturday"), (518_400, nil), (24_300, "at 12 AM"), (24_600, "at 12 oh 5 AM"), (67_500, "at 12 PM")] as [(Double, String?)])
    func aMomentIsSaidAsInEnglish(ahead: Double, words: String?) { #expect((Self.now + ahead).spokenAhead(of: Self.now, timeZone: Self.zone) == words) }

    @Test func aTableOfThem() throws {
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_PHRASES"] else { return }
        let parts = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../voice-parts").standardized
        let pronunciation = try? Pronunciation(Library(parts.appending(path: "lib/libespeak-ng.dylib")), data: parts.appending(path: "data"))
        var table = "# What the hub says aloud\n"
        for (title, lines) in Self.all {
            table += "\n## \(title)\n\n| Of | Topic | With names | Without | Sounds, with names |\n| --- | --- | --- | --- | --- |\n"
            for line in lines { table += "| \(line.of) | \(line.topic) | \(line.phrase?.named ?? "nothing") | \(line.phrase?.bare ?? "nothing") | \(line.phrase.map { pronunciation?.sounds(of: $0.named) ?? "" } ?? "") |\n" }
        }
        try table.write(to: URL(filePath: folder).appending(path: "phrases.md"), atomically: true, encoding: .utf8)
    }
}
