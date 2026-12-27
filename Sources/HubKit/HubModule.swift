import NotchShell
import SwiftUI

/// One thing the hub can do: agents, music, the load of the Mac. The hub knows a module only by this.
///
/// A module says what it has and never where it goes. A part it does not have stays `nil`.
/// Everything here is asked again after each `changes.tell()`, so it has to be quick to answer.
@MainActor
public struct HubModule: Identifiable {
    public struct ID: Hashable, Sendable {
        let value: String
        public init(_ value: String) { self.value = value }
    }

    public let id: ID
    public let name: String
    let changes: ModuleChanges
    /// Works until it is cancelled. Then the module has let go of everything it held.
    let run: () async -> Void
    /// What it would put beside the camera now.
    let glance: () -> Glance?
    let section: ModuleSection?
    let attention: ModuleAttention?

    public init(
        id: ID, name: String, changes: ModuleChanges, run: @escaping () async -> Void,
        glance: @escaping () -> Glance? = { nil }, section: ModuleSection? = nil, attention: ModuleAttention? = nil
    ) {
        self.id = id
        self.name = name
        self.changes = changes
        self.run = run
        self.glance = glance
        self.section = section
        self.attention = attention
    }
}

/// How a module says that something about it is different now.
@MainActor
public final class ModuleChanges {
    var listener: () -> Void = {}
    public init() {}
    public func tell() { listener() }
}

/// A module's part of the open hub. It is as tall as it needs to be: the hub scrolls, not the section.
@MainActor
public struct ModuleSection {
    /// An empty one is left out with its heading.
    let isEmpty: () -> Bool
    /// The hub has been open with this in it, and is closed again.
    let seen: () -> Void
    let content: (_ dismiss: @escaping () -> Void) -> AnyView

    public init(
        isEmpty: @escaping () -> Bool, seen: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (_ dismiss: @escaping () -> Void) -> some View
    ) {
        self.isEmpty = isEmpty
        self.seen = seen
        self.content = { AnyView(content($0)) }
    }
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
