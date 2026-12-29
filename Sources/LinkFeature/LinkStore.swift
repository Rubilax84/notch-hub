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
        case failed
    }

    public private(set) var logins: [AgentLogin] = []
    public private(set) var steps: [AgentLogin.ID: Step] = [:]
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
    public init(_ linker: (any AgentLinker)?) { self.linker = linker }

    /// One with the plugin of an earlier hub, or else one whose requests could come here and do not. The latter is `nil` as soon as those of
    /// one login do: whoever has several has chosen. An agent that nobody works with is not offered either.
    var offered: AgentLogin? { outdated.first ?? (logins.contains(where: \.isLinked) ? nil : logins.first(where: \.isInUse)) }
    private var outdated: [AgentLogin] { logins.filter(\.isOutdated) }
    private var isWorking: Bool { steps.values.contains { $0 != .failed } }

    public func look() async {
        guard let linker, !isWorking, looking != turn else { return }
        turn += 1
        let mine = turn
        looking = mine
        let latest = await linker.logins()
        if looking == mine { looking = nil }
        guard mine == turn, !Task.isCancelled, latest != logins else { return }
        withAnimation(Motion.change) { logins = latest }
    }

    public func turn(_ login: AgentLogin, on: Bool) {
        guard let linker, steps[login.id].map({ $0 == .failed }) ?? true else { return }
        turn += 1
        steps[login.id] = .working(on: on)
        Task {
            let isDone = on ? await linker.link(login.id) : await linker.unlink(login.id)
            withAnimation(Motion.change) {
                steps[login.id] = isDone ? nil : .failed
                if isDone { logins = logins.map { $0.id == login.id ? AgentLogin(id: $0.id, name: $0.name, isLinked: on, isInUse: $0.isInUse) : $0 } }
            }
            if !isDone { await look() } // half of it may be done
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
