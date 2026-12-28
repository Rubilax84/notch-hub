import Activities
import Foundation
import Observation

/// The programs that have asked to show something, and what the user has said. Kept by macOS.
@MainActor @Observable
final class KnownClients: ClientChoices {
    struct Known: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        let isVerified: Bool
        var isAllowed: Bool
    }

    private static let key = "clients"

    /// In the order of their names.
    private(set) var all: [Known]
    /// A choice was made in the settings.
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        all = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Known].self, from: $0) } ?? []
    }

    func isAllowed(_ client: Client) -> Bool? { all.first { $0.id == client.id }?.isAllowed }

    func set(_ client: Client, isAllowed: Bool) {
        all.removeAll { $0.id == client.id }
        all.append(Known(id: client.id, name: client.name, isVerified: client.isVerified, isAllowed: isAllowed))
        all.sort { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
        save()
    }

    func turn(_ known: Known, on: Bool) {
        guard let index = all.firstIndex(where: { $0.id == known.id }) else { return }
        all[index].isAllowed = on
        save()
        onChange()
    }

    private func save() { defaults.set(try? JSONEncoder().encode(all), forKey: Self.key) }
}
