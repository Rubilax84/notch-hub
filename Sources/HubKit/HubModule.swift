import NotchShell
import SwiftUI

/// One thing the hub can do: agents, music, the load of the Mac. The hub knows a module only by this.
///
/// A module says what it has and never where it goes. A part it does not have stays `nil`.
/// Everything here is asked again after each `changes.tell()`, so it has to be quick to answer.
@MainActor
public struct HubModule: Identifiable {
    public struct ID: Hashable, Sendable {
        public let value: String
        public init(_ value: String) { self.value = value }
    }

    public let id: ID
    public let name: String
    let changes: ModuleChanges
    /// A module that is switched on again is made anew. It has the id of the old one and nothing else of it.
    var instance: ObjectIdentifier { ObjectIdentifier(changes) }
    /// Works until it is cancelled. Then the module has let go of everything it held.
    let run: () async -> Void
    /// What it would put beside the camera now.
    let glance: () -> Glance?
    /// All that has come to be so and was neither seen nor put away. The hub decides what of it is new, and has the edge of the notch light up once.
    let happenings: () -> [Happening]
    /// A calm light around the closed notch, for how something is and not for what has happened. Of several modules the first has it.
    let glow: () -> Color?
    /// Somebody has clicked on the words of the note or the progress with this id. Opens that very thing, as a click in the hub does, and tells whether
    /// it did. If not, the hub opens with the module's page. It never answers or allows anything.
    let openNote: (_ id: String) -> Bool
    let section: ModuleSection?
    let attention: ModuleAttention?
    /// Somebody has opened the hub, whether this module has anything in it or not. A tile that is not there cannot ask by being looked at.
    let opened: () -> Void
    /// What it needs on this Mac and does not have, in a sentence for the settings; the hub itself says nothing of it.
    public let lack: () -> String?

    public init(
        id: ID, name: String, changes: ModuleChanges, run: @escaping () async -> Void,
        glance: @escaping () -> Glance? = { nil }, happenings: @escaping () -> [Happening] = { [] }, glow: @escaping () -> Color? = { nil }, openNote: @escaping (_ id: String) -> Bool = { _ in false }, section: ModuleSection? = nil, attention: ModuleAttention? = nil,
        opened: @escaping () -> Void = {}, lack: @escaping () -> String? = { nil }
    ) {
        self.id = id
        self.name = name
        self.changes = changes
        self.run = run
        self.glance = glance
        self.happenings = happenings
        self.glow = glow
        self.openNote = openNote
        self.section = section
        self.attention = attention
        self.opened = opened
        self.lack = lack
    }
}

/// How a module says that something about it is different now.
@MainActor
public final class ModuleChanges {
    var listener: () -> Void = {}
    public init() {}
    public func tell() { listener() }
}

/// What a module opens the hub for by itself.
@MainActor
public struct ModuleAttention {
    let current: () -> Attention?
    let content: (_ dismiss: @escaping () -> Void) -> AnyView

    public init(current: @escaping () -> Attention?, @ViewBuilder content: @escaping (_ dismiss: @escaping () -> Void) -> some View) {
        self.current = current
        self.content = { AnyView(content($0)) }
    }
}
