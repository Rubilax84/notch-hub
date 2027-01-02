@testable import AgentsFeature
import Core
import Foundation
import HubKit
import PhoneWords
import Testing
import TestSupport
import VisibleText

/// What the phone is told of agents, and that it is told nothing of all else.
@MainActor
struct PhoneFactsTests {
    private static let folder = "/Users/dev/work/shop"

    private static func session(_ name: String = "Checkout tests", _ activity: Session.Activity = .waiting, _ source: AgentSource = .test, folder: String = Self.folder) -> Session {
        Session(id: .init(source: source, value: "s"), name: name, folder: URL(filePath: folder), activity: activity, since: .now, processID: 1)
    }

    private func card(_ ask: Ask = .leave([.init(label: "command", text: "cat secret")]), _ tool: String? = "Bash", _ agent: String = "Claude", on computer: String? = nil, folder: String? = Self.folder, _ kind: CardFace.Kind = .request(deadline: .now)) -> PhoneFact? {
        CardFace(id: RequestID(), request: PermissionRequest(source: AgentSource(name: agent, computer: computer), sessionID: "s", folder: folder, tool: tool, ask: ask), kind: kind).phone(of: nil)
    }

    private func row(_ activity: Session.Activity, _ agent: String = "Claude", cause: StopCause? = nil, isFinished: Bool = false, asks: Bool = false, isNews: Bool = true) -> SessionRow {
        let session = Self.session("Checkout tests", activity, AgentSource(name: agent))
        return SessionRow(
            session: session, finished: isFinished || cause != nil ? FinishedTurn(ended: .now, isNews: isNews, cause: cause) : nil,
            question: asks ? OpenQuestion(NextStep(session: session.id, moment: .now, question: "Secret?"), isNews: isNews) : nil
        )
    }

    @Test(arguments: [
        ("Bash", .command), ("Edit", .edit), ("MultiEdit", .edit), ("Write", .edit), ("NotebookEdit", .edit), ("apply_patch", .edit), ("Read", .read), ("WebFetch", .web), ("WebSearch", .web), ("mcp__mail__send", .tool), ("", .tool), (nil, nil),
    ] as [(String?, PhoneFact.What?)])
    func aCardTellsTheKindOfTool(tool: String?, what: PhoneFact.What?) { #expect(card(.leave([]), tool) == PhoneFact(.claude, .waits(what), in: Self.folder)) }

    @Test func aQuestionAndAPlanAreTold() {
        #expect(card(.questions([.test()]), "AskUserQuestion")?.thing == .agent(.claude, .waits(.question)))
        let questions = ["First?", "Second?"].map { Question(topic: "", text: $0, options: [], takesSeveral: false) }
        #expect(card(.questions(questions), "AskUserQuestion")?.asked?.words == "First?" && card(.questions([]), "AskUserQuestion")?.asked == nil)
        #expect(card(.plan(Plan(text: "secret", file: "f")), "ExitPlanMode")?.thing == .agent(.claude, .waits(.plan)))
    }

    @Test func onlyACardThatWaitsIsTold() {
        for kind in [CardFace.Kind.sending(deadline: .now), .notice(.unreadable), .notice(.tooLong), .notice(.unprovenClient), .notice(.notAllTold)] { #expect(card(kind)?.thing == .agent(.claude, .waits(.command)), "\(kind)") }
        #expect(card(.notice(.needsMoreThanYesOrNo))?.thing == .agent(.claude, .waits(.question)))
        for kind in [CardFace.Kind.notice(.checkInAgent), .notice(.timeIsUp), .unconfirmed(isCertain: true), .unconfirmed(isCertain: false)] { #expect(card(kind) == nil, "\(kind)") }
    }

    private func card(_ kind: CardFace.Kind) -> PhoneFact? { card(.leave([]), "Bash", "Claude", on: nil, folder: Self.folder, kind) }

    @Test func onlyAgentsThatTheRelayKnowsAreTold() {
        #expect(card(.leave([]), "Bash", "Codex")?.thing == .agent(.codex, .waits(.command)) && card(.leave([]), "Bash", "Antigravity")?.thing == .agent(.antigravity, .waits(.command)) && card(.leave([]), "Bash", "Other") == nil)
        #expect(card(.leave([]), "Bash", "Claude", on: "build-vm") == PhoneFact(.claude, .waits(.command), in: Self.folder), "nothing is told of the computer")
        #expect(card(.leave([]), "Bash", folder: nil)?.project == nil && row(.waiting, "Other").phone == nil)
    }

    @Test func aSessionTellsOnlyThatSomebodyHasToCome() {
        func fact(_ matter: PhoneFact.Matter) -> PhoneFact { PhoneFact(.claude, matter, in: Self.folder, titled: "Checkout tests") }
        #expect(row(.waiting).phone == fact(.waits(nil)) && row(.waiting).phone?.project?.words == "shop")
        #expect(row(.idle, isFinished: true, asks: true).phone == PhoneFact(.claude, .waits(.question), in: Self.folder, titled: "Checkout tests", asking: "Secret?"))
        let causes: [(StopCause, PhoneFact.Why?)] = [(.tooManyRequests, .limit), (.billing, .billing), (.signIn, .signIn), (.other, nil)]
        for (cause, why) in causes { #expect(row(.idle, cause: cause).phone == fact(.failed(why)), "\(cause)") }
        #expect(row(.idle, cause: .interrupted).phone == nil && causes.count + 1 == StopCause.allCases.count, "the relay would say that there was an error")
        for quiet in [row(.working), row(.background), row(.idle), row(.unknown), row(.idle, isFinished: true)] { #expect(quiet.phone == nil) }
    }

    @Test func aSessionWithoutANameOfItsOwnIsNotNamed() {
        for (name, folder, title) in [("Checkout tests", Self.folder, "Checkout tests"), ("shop", Self.folder, nil), ("shop\u{27E8}U+2013\u{27E9}api", "/work/shop\u{2013}api", nil), ("Shop", Self.folder, "Shop")] as [(String, String, String?)] {
            #expect(Self.session(name, folder: folder).title == title, "\(name)")
        }
        let row = SessionRow(session: Self.session("shop"), isFinished: false)
        #expect(row.phone == PhoneFact(.claude, .waits(nil), in: Self.folder) && row.phone?.session == nil && row.phone?.project?.words == "shop")
    }

    /// On this Mac and on a server.
    @Test(arguments: [nil, "build-vm"])
    func aCardNamesTheSessionThatAsks(computer: String?) {
        let source = AgentSource(name: "Claude", computer: computer), asked = PermissionRequest(source: source, sessionID: "s", folder: "/Users/dev/work/shop/api", tool: "Bash", parts: [])
        let face = CardFace(id: RequestID(), request: asked, kind: .request(deadline: .now))
        #expect(face.phone(of: Self.session("Shop \u{2013} tests".visibleInLine, .waiting, source))?.session?.words == "Shop \u{2013} tests", "not spelled out as in the list")
        let bare = face.phone(of: Self.session("shop", .waiting, source))
        #expect(bare?.session == nil && bare?.project?.words == "api" && face.phone(of: nil)?.session == nil)
        #expect(SessionRow(session: Self.session("Checkout tests", .waiting, source), isFinished: false).phone?.session?.words == "Checkout tests")
    }

    @Test func theHubIsToldWithWhatHasHappened() {
        for row in [row(.waiting), row(.idle, isFinished: true, asks: true), row(.idle, cause: .billing)] { #expect(row.phone != nil && row.happening?.phone == row.phone) }
        #expect(row(.idle, isFinished: true).happening?.phone == nil)
        #expect(row(.idle, cause: .billing, isNews: false).happening == nil && row(.idle, isFinished: true, asks: true, isNews: false).happening == nil, "what was seen")
    }
}
