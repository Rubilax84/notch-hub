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

    /// Only after the user has been told what is put there. One that is new is remembered at once: something of ours may be on it from now on.
    func setUp(_ host: RemoteHost) {
        guard !isBusy(host) else { return }
        if !all.contains(where: { $0.host == host }) { preferences.servers.append(Server(host: host)) }
        begin(.settingUp, host) { [installer] in await installer.setUp(host).map(Step.notSetUp) }
    }

    /// Takes away what is there, and then the server from the list.
    func remove(_ host: RemoteHost) {
        guard !isBusy(host), all.contains(where: { $0.host == host }) else { return }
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
