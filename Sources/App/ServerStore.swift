import Observation
import RemoteHosts

/// The servers the user has added, and the way of a click to what is put on them or taken away.
@MainActor @Observable
final class ServerStore {
    /// What is under way with a server, or how that has failed.
    enum Step: Equatable {
        case settingUp, removing, notSetUp(SetUpFailure), notRemoved(SetUpFailure)

        /// It is not connected to meanwhile. One that lacks a part only works without it.
        var isInTheWay: Bool { if case .notSetUp(let failure) = self { !failure.isPartial } else { true } }
    }
    /// What has been typed as the name of one to add.
    enum Entry: Equatable { case new(RemoteHost), known, noName }

    private(set) var steps: [RemoteHost: Step] = [:]
    @ObservationIgnored private var work: [RemoteHost: Task<Void, Never>] = [:]
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let installer: any RemoteInstaller

    init(_ preferences: Preferences, installer: any RemoteInstaller) {
        self.preferences = preferences
        self.installer = installer
    }

    /// In the order in which they were added.
    var all: [Server] { preferences.servers }

    /// Those to be connected to.
    var wanted: Set<RemoteHost> { Set(all.filter { $0.isOn && steps[$0.host]?.isInTheWay != true }.map(\.host)) }

    func read(_ typed: String) -> Entry {
        guard let host = RemoteHost(typed.trimmingCharacters(in: .whitespacesAndNewlines)) else { return .noName }
        return all.contains { $0.host == host } ? .known : .new(host)
    }

    /// Those of `names` that are not in the list yet.
    func others(of names: [RemoteHost]) -> [RemoteHost] { names.filter { name in !all.contains { $0.host == name } } }

    func turn(_ host: RemoteHost, on: Bool) {
        guard let index = all.firstIndex(where: { $0.host == host }) else { return }
        preferences.servers[index].isOn = on
    }

    /// Only after the user has been told what is put there. One that is new is remembered at once: something of ours may be on it from now on,
    /// until it is known that setting up has not come so far.
    func setUp(_ host: RemoteHost) {
        guard !isBusy(host) else { return }
        let mayHoldOurs = all.first { $0.host == host }.map(\.mayHoldOurs) ?? false
        if !all.contains(where: { $0.host == host }) { preferences.servers.append(Server(host: host)) }
        note(host, mayHoldOurs: true)
        begin(.settingUp, host) { [weak self, installer] in
            let failure = await installer.setUp(host)
            if !mayHoldOurs, failure?.isBeforeAnything == true, !Task.isCancelled { self?.note(host, mayHoldOurs: false) }
            return failure.map(Step.notSetUp)
        }
    }

    /// It was signed in to, so what is there may be from another time or another Mac.
    func reached(_ host: RemoteHost) { note(host, mayHoldOurs: true) }

    /// Takes away what is there, and then the server from the list. Where nothing can be there nobody is asked: it may not even exist.
    func remove(_ host: RemoteHost) {
        guard !isBusy(host), let server = all.first(where: { $0.host == host }) else { return }
        guard server.mayHoldOurs else { return forget(host) }
        begin(.removing, host) { [weak self, installer] in
            if let failure = await installer.remove(host) { return .notRemoved(failure) }
            if !Task.isCancelled { self?.forget(host) }
            return nil
        }
    }

    /// Takes it from the list whatever is still there. Only after the user has been told of that.
    func forget(_ host: RemoteHost) {
        preferences.servers.removeAll { $0.host == host }
        steps[host] = nil
    }

    /// Leaves it as it is after a failure.
    func keep(_ host: RemoteHost) { if !isBusy(host) { steps[host] = nil } }

    /// Ends what is under way. How far it has come is seen when it is connected to.
    func cancel(_ host: RemoteHost) { work[host]?.cancel() }

    private func note(_ host: RemoteHost, mayHoldOurs: Bool) {
        guard let index = all.firstIndex(where: { $0.host == host }), all[index].mayHoldOurs != mayHoldOurs else { return }
        preferences.servers[index].mayHoldOurs = mayHoldOurs
    }

    private func isBusy(_ host: RemoteHost) -> Bool { steps[host] == .settingUp || steps[host] == .removing }

    private func begin(_ step: Step, _ host: RemoteHost, _ action: @escaping @MainActor () async -> Step?) {
        steps[host] = step
        work[host] = Task {
            let failure = await action()
            steps[host] = Task.isCancelled ? nil : failure
            work[host] = nil
        }
    }
}
