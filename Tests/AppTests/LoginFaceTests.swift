import AgentLink
import LinkFeature
@testable import NotchHub
import Testing

@MainActor
struct LoginFaceTests {
    private struct Agent: AgentLinker {
        var names: [String] = []
        var absent = AgentAbsence.missing
        func logins() async -> [AgentLogin] { names.map { AgentLogin(id: $0, name: nil, isLinked: false) } }
        func absence() -> AgentAbsence { absent }
        func link(_ id: String) async -> Bool { true }
        func unlink(_ id: String) async -> Bool { true }
    }

    private func detail(_ words: ConnectionWords, isLately: Bool = false, isRunning: Bool? = nil, _ hindrance: LoginFace.Hindrance? = nil) -> String {
        LoginFace(AgentLogin(id: "u", name: nil, isLinked: true), nil, words, isLately: isLately, isRunning: isRunning, hindrance).detail
    }

    /// Whoever connects is not to be surprised by the first plan.
    @Test func theOfferNamesAllThatCanBeAnswered() {
        for word in ["request", "question", "plan"] {
            #expect(LinkWords.claude.gain.contains(word) && !LinkWords.codex.gain.contains(word) == (word != "request"), "\(word)")
        }
        #expect(LinkWords.claude.purpose.contains("question") && LinkWords.claude.purpose.contains("plan") && !LinkWords.codex.purpose.contains("plan"))
    }

    @Test func whatIsToBeDoneOnceIsSaidOnce() {
        #expect(detail(.claude, isLately: true) == "Connected. Works in sessions you start from now on." && detail(.claude) == "Connected.")
        #expect(detail(.codex, isLately: true) == "Connected. Start it anew and choose to trust the hook.")
        #expect(detail(.codex) == "Connected. If nothing comes, trust the hook in Codex.", "nobody can tell from here whether that was done")
    }

    /// Said before they say yes: "allow or deny it there" is not true of all of them.
    @Test func theOfferOfCodexSaysWhatCannotBeAnsweredHere() {
        #expect(LinkWords.codex.note.contains("Some requests can only be answered in Codex") && !LinkWords.claude.note.contains("only be answered"))
    }

    @Test func oneThatIsConnectedInVainSaysWhy() {
        for isLately in [true, false] {
            #expect(LoginFace.Hindrance.allCases.map { detail(.codex, isLately: isLately, $0) }
                == ["Connected, but Sessions is off.", "Connected, but answering is off.", "Connected, but answering could not start."])
        }
    }

    /// The hub has nothing of an agent that does not run, and a switch that is on beside an empty hub looks broken.
    @Test func oneWithoutASessionSaysSo() {
        #expect([ConnectionWords.claude, .codex].map { detail($0, isRunning: false) } == ["Connected. No session is running.", "Connected. No session is running."])
        #expect(detail(.claude, isRunning: true) == "Connected." && detail(.codex, isRunning: true).contains("trust the hook"))
        #expect(detail(.codex, isLately: true, isRunning: false).contains("choose to trust the hook"), "what is to be done comes first")
        #expect(detail(.codex, isRunning: false, .sessionsOff) == "Connected, but Sessions is off.")
    }

    @Test func aStepAndAnEarlierConnectionSpeakFirst() {
        let old = AgentLogin(id: "u", name: nil, isLinked: false, isOutdated: true), none = AgentLogin(id: "u", name: nil, isLinked: false)
        func face(_ login: AgentLogin, _ step: LinkStore.Step? = nil) -> [String] {
            let face = LoginFace(login, step, .codex, isLately: true, .sessionsOff)
            return [face.detail, face.isOn ? "on" : "off"]
        }
        #expect(face(old) == ["Its connection is from an earlier Notch Hub.", "on"] && face(none) == ["Not connected. It asks in its own window.", "off"])
        #expect(face(old, .working(on: true)) == ["Updating…", "on"] && face(none, .working(on: true)) == ["Connecting…", "on"] && face(old, .working(on: false)) == ["Disconnecting…", "off"])
        #expect(face(none, .failed(on: true)) == ["Codex did not take the change. Try again.", "off"] && face(old, .failed(on: false))[1] == "on")
    }

    @Test func theLightTellsAtAGlanceWhetherSomethingIsToBeDone() {
        let linked = AgentLogin(id: "u", name: nil, isLinked: true), old = AgentLogin(id: "u", name: nil, isLinked: false, isOutdated: true), none = AgentLogin(id: "u", name: nil, isLinked: false)
        func light(_ login: AgentLogin, _ step: LinkStore.Step? = nil, _ hindrance: LoginFace.Hindrance? = nil) -> ConnectionLight { LoginFace(login, step, .claude, isLately: false, hindrance).light }
        func lately(_ words: ConnectionWords) -> ConnectionLight { LoginFace(linked, nil, words, isLately: true, nil).light }
        #expect(lately(.claude) == .good && lately(.codex) == .attention, "one of them has to be trusted first")
        #expect(light(linked) == .good && light(old) == .attention && light(none) == .off)
        #expect(LoginFace.Hindrance.allCases.allSatisfy { light(linked, nil, $0) == .attention && light(none, nil, $0) == .off })
        #expect(light(linked, .working(on: false)) == .underWay && light(linked, .failed(on: false)) == .broken && light(none, .failed(on: true)) == .broken)
    }

    private func lines(_ claude: Agent?, _ codex: Agent?, isLooked: Bool = true) async -> [String] {
        let all = [AgentConnection(id: "claude", words: .claude, store: LinkStore(claude)), AgentConnection(id: "codex", words: .codex, store: LinkStore(codex))]
        if isLooked { for one in all { await one.store.look() } }
        return AbsenceLines.all(of: all)
    }

    @Test func whoeverFindsNoAgentLearnsWhy() async {
        let here = Agent(names: ["u"]), silent = Agent(absent: .silent), missing = Agent(), unused = Agent(absent: .unused)
        #expect(AbsenceLines.all(of: []) == ["Move Notch Hub to Applications to connect agents."])
        #expect(await lines(here, missing) == [], "not everybody has all of them")
        #expect(await lines(here, unused) == [])
        #expect(await lines(here, silent) == ["Codex did not answer."])
        #expect(await lines(silent, missing) == ["Claude Code did not answer."])
        #expect(await lines(missing, missing) == ["Claude Code was not found on this Mac.", "Codex was not found on this Mac."])
        #expect(await lines(unused, missing) == ["Claude Code was not used on this Mac yet.", "Codex was not found on this Mac."])
        #expect(await lines(nil, nil) == ["This copy of Notch Hub cannot connect Claude Code.", "This copy of Notch Hub cannot connect Codex."])
        #expect(await lines(here, here, isLooked: false) == ["Looking for agents…"])
    }
}
