import AgentLink
import HubStyle
import NotchShell
import Observation
import SwiftUI

/// Which logins bring their requests to the notch, and the way of a click to whoever changes that.
@MainActor @Observable
public final class LinkStore {
    /// What has become of a click.
    public enum Step: Equatable {
        /// To be linked, or not to be.
        case working(on: Bool)
        case failed(on: Bool)

        public var isUnderWay: Bool { if case .working = self { true } else { false } }
    }

    public private(set) var logins: [AgentLogin] = []
    public private(set) var steps: [AgentLogin.ID: Step] = [:]
    /// Why there is no login. `nil` also before the first look has ended.
    public private(set) var absence: AgentAbsence?
    /// Linked since the app was started: the agent may still have to be started anew.
    public private(set) var linkedLately: Set<AgentLogin.ID> = []
    /// Linked by the offer just now: that is said until the hub is closed.
    private(set) var isFresh = false
    /// The hub has been open with the offer in it.
    private(set) var isSeen = false

    @ObservationIgnored private let linker: (any AgentLinker)?
    /// Counts what may change the answer to a look, so that an older answer does not undo a newer one.
    @ObservationIgnored private var turn = 0
    /// The turn of the look that is under way.
    @ObservationIgnored private var looking: Int?

    /// `linker` is `nil` where there is nothing to link with.
    public init(_ linker: (any AgentLinker)?) {
        self.linker = linker
        absence = linker == nil ? .unsupported : nil
    }

    /// One with the plugin of an earlier hub, or else one whose requests could come here and do not. The latter is `nil` as soon as those of
    /// one login do: whoever has several has chosen. An agent that nobody works with is not offered either.
    var offered: AgentLogin? { outdated.first ?? (logins.contains(where: \.isLinked) ? nil : logins.first(where: \.isInUse)) }
    private var outdated: [AgentLogin] { logins.filter(\.isOutdated) }
    private var isWorking: Bool { steps.values.contains(where: \.isUnderWay) }

    public func look() async {
        guard let linker, !isWorking, looking != turn else { return }
        turn += 1
        let mine = turn
        looking = mine
        let latest = await linker.logins()
        if looking == mine { looking = nil }
        guard mine == turn, !Task.isCancelled else { return }
        let met = Set(latest.filter { steps[$0.id]?.isMet(by: $0) == true }.map(\.id)), reason = latest.isEmpty ? linker.absence() : nil
        linkedLately = linkedLately.union(met).intersection(latest.filter(\.isLinked).map(\.id))
        guard latest != logins || !met.isEmpty || reason != absence else { return }
        withAnimation(Motion.change) { (logins, steps, absence) = (latest, steps.filter { !met.contains($0.key) }, reason) }
    }

    public func turn(_ login: AgentLogin, on: Bool) {
        guard let linker, steps[login.id]?.isUnderWay != true else { return }
        turn += 1
        steps[login.id] = .working(on: on)
        Task {
            let isDone = on ? await linker.link(login.id) : await linker.unlink(login.id)
            withAnimation(Motion.change) {
                steps[login.id] = isDone ? nil : .failed(on: on)
                guard isDone else { return }
                if on { linkedLately.insert(login.id) } else { linkedLately.remove(login.id) }
                logins = logins.map { $0.id == login.id ? AgentLogin(id: $0.id, name: $0.name, isLinked: on, isInUse: $0.isInUse) : $0 }
            }
            if !isDone { await look() } // half of it may be done, or all of it
        }
    }

    /// The same from the offer, which then says how it went. All that are from an earlier hub are brought up to date together.
    func accept() {
        guard let offered else { return }
        isFresh = true
        for login in outdated.isEmpty ? [offered] : outdated { turn(login, on: true) }
    }

    /// The hub was open with it, and is closed.
    func closed() {
        if !isWorking, offered == nil { isFresh = false }
        isSeen = true
    }
}

private extension LinkStore.Step {
    /// It failed, and yet it is as it was wanted: somebody has done it by hand.
    func isMet(by login: AgentLogin) -> Bool {
        if case .failed(let on) = self { on ? login.isLinked : !login.isLinked && !login.isOutdated } else { false }
    }
}
