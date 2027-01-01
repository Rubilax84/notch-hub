@testable import AgentsFeature
import Core
import Foundation
import HubKit
import PhoneWords
import Testing
import TestSupport

/// What the phone is told of agents, and that it is told nothing of all else.
@MainActor
struct PhoneFactsTests {
    private static let folder = "/Users/dev/work/shop"

    private func card(_ ask: Ask = .leave([.init(label: "command", text: "cat secret")]), _ tool: String? = "Bash", _ agent: String = "Claude", on computer: String? = nil, folder: String? = Self.folder, _ kind: CardFace.Kind = .request(deadline: .now)) -> PhoneFact? {
        CardFace(id: RequestID(), request: PermissionRequest(source: AgentSource(name: agent, computer: computer), sessionID: "s", folder: folder, tool: tool, ask: ask), kind: kind).phone
    }

    private func row(_ activity: Session.Activity, _ agent: String = "Claude", cause: StopCause? = nil, isFinished: Bool = false, asks: Bool = false, isNews: Bool = true) -> SessionRow {
        let session = Session(id: .init(source: AgentSource(name: agent), value: "s"), name: "Secret title", folder: URL(filePath: Self.folder), activity: activity, since: .now, processID: 1)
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
        #expect(card(.questions([.test()]), "AskUserQuestion")?.matter == .waits(.question))
        #expect(card(.plan(Plan(text: "secret", file: "f")), "ExitPlanMode")?.matter == .waits(.plan))
    }

    @Test func onlyACardThatWaitsIsTold() {
        for kind in [CardFace.Kind.sending(deadline: .now), .notice(.unreadable), .notice(.tooLong), .notice(.unprovenClient), .notice(.notAllTold)] { #expect(card(kind)?.matter == .waits(.command), "\(kind)") }
        #expect(card(.notice(.needsMoreThanYesOrNo))?.matter == .waits(.question))
        for kind in [CardFace.Kind.notice(.checkInAgent), .notice(.timeIsUp), .unconfirmed(isCertain: true), .unconfirmed(isCertain: false)] { #expect(card(kind) == nil, "\(kind)") }
    }

    private func card(_ kind: CardFace.Kind) -> PhoneFact? { card(.leave([]), "Bash", "Claude", on: nil, folder: Self.folder, kind) }

    @Test func onlyAgentsThatTheRelayKnowsAreTold() {
        #expect(card(.leave([]), "Bash", "Codex")?.agent == .codex && card(.leave([]), "Bash", "Antigravity")?.agent == .antigravity && card(.leave([]), "Bash", "Other") == nil)
        #expect(card(.leave([]), "Bash", "Claude", on: "build-vm") == PhoneFact(.claude, .waits(.command), in: Self.folder), "nothing is told of the computer")
        #expect(card(.leave([]), "Bash", folder: nil)?.project == nil && row(.waiting, "Other").phone == nil)
    }

    @Test func aSessionTellsOnlyThatSomebodyHasToCome() {
        func fact(_ matter: PhoneFact.Matter) -> PhoneFact { PhoneFact(.claude, matter, in: Self.folder) }
        #expect(row(.waiting).phone == fact(.waits(nil)) && row(.waiting).phone?.project?.words == "shop")
        #expect(row(.idle, isFinished: true, asks: true).phone == fact(.waits(.question)))
        let causes: [(StopCause, PhoneFact.Why?)] = [(.tooManyRequests, .limit), (.billing, .billing), (.signIn, .signIn), (.other, nil)]
        for (cause, why) in causes { #expect(row(.idle, cause: cause).phone == fact(.failed(why)), "\(cause)") }
        for quiet in [row(.working), row(.background), row(.idle), row(.unknown), row(.idle, isFinished: true)] { #expect(quiet.phone == nil) }
    }

    @Test func theHubIsToldWithWhatHasHappened() {
        for row in [row(.waiting), row(.idle, isFinished: true, asks: true), row(.idle, cause: .billing)] { #expect(row.phone != nil && row.happening?.phone == row.phone) }
        #expect(row(.idle, isFinished: true).happening?.phone == nil)
        #expect(row(.idle, cause: .billing, isNews: false).happening == nil && row(.idle, isFinished: true, asks: true, isNews: false).happening == nil, "what was seen")
    }
}
