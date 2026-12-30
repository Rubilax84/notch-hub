import Core
import Foundation
import Limits
@testable import LimitsFeature
@testable import NotchHub
import Testing
import TestSupport

/// Both logins have used up all they had.
private struct Told: LimitSource {
    let now: Date
    func questions() -> [LimitQuestion] {
        [(nil, 1.0), ("work", 2.0)].map { profile, hours in
            let window = LimitWindow(minutes: 300, percent: 100, resets: now + hours * 3600)!
            let owner = LimitOwner(agent: "Claude", profile: profile)
            return LimitQuestion(of: owner) { .told([LimitReading(owner: owner, windows: [window], asOf: now)]) }
        }
    }
}

/// The limits, asked for on behalf of a session.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct KnownLimitsTests {
    private func session(_ profile: String? = nil, of agent: String = "Claude", on computer: String? = nil) -> Session {
        Session(
            id: SessionID(source: AgentSource(name: agent, computer: computer), value: "a"), name: "a", folder: URL(filePath: "/work/shop"), activity: .idle, since: .now,
            processID: 1, profile: profile
        )
    }

    @Test func eachSessionHasTheLimitsOfItsOwnLogin() async {
        let known = KnownLimits(), now = Date.now
        #expect(known.end(for: session()) == nil, "the module is off")
        let store = LimitsStore(survey: LimitSurvey([Told(now: now)])) {}
        known.limits = store
        #expect(known.end(for: session()) == nil, "nobody was asked yet")
        let run = Task { await store.follow() }
        defer { run.cancel() }
        #expect(await eventually { store.request(); return store.phase == .answered })
        #expect(known.end(for: session()) == now + 3600 && known.end(for: session("work")) == now + 7200)
        #expect(known.end(for: session("another")) == nil && known.end(for: session(of: "Codex")) == nil)
        #expect(known.end(for: session(on: "dev-vm")) == nil, "whose login that is there is not known")
    }
}
