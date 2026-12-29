import HubStyle
import SwiftUI

/// A module's part of the open hub: tiles in the overview, and a page behind them.
@MainActor
public struct ModuleSection {
    /// Asked again after each change. No tiles: the module is not in the hub now, and an open page of it is closed.
    let tiles: () -> [ModuleTile]
    /// The hub has been open with this in it, and is closed again.
    let seen: () -> Void
    let closed: ClosedTiles?
    let page: ((_ dismiss: @escaping () -> Void) -> AnyView)?

    public init(tiles: @escaping () -> [ModuleTile], seen: @escaping () -> Void = {}, closed: ClosedTiles? = nil) {
        self.tiles = tiles
        self.seen = seen
        self.closed = closed
        page = nil
    }

    /// The page is as tall as it needs to be and has no margins of its own: the hub scrolls it, names it by the module and leads back.
    public init(
        tiles: @escaping () -> [ModuleTile], seen: @escaping () -> Void = {}, closed: ClosedTiles? = nil,
        @ViewBuilder page: @escaping (_ dismiss: @escaping () -> Void) -> some View
    ) {
        self.tiles = tiles
        self.seen = seen
        self.closed = closed
        self.page = { AnyView(page($0)) }
    }
}

/// What the user has put away of a module that has tiles with `putAway`: the hub leads back to it.
@MainActor
public struct ClosedTiles {
    /// Some of it is still as it was put away. Asked again after each change.
    let areThere: () -> Bool
    /// Take all of it back, also what is not there just now.
    let show: () -> Void

    public init(areThere: @escaping () -> Bool, show: @escaping () -> Void) {
        self.areThere = areThere
        self.show = show
    }
}

/// One tile of the overview. The module says what is on it; the hub draws its surface and gives it a place.
@MainActor
public struct ModuleTile {
    public enum Width: Sendable {
        /// Stands beside another half. One that is left alone takes the full width.
        case half
        case full
    }

    /// Another one than that of every other tile of the module, and the same for as long as it is about the same thing.
    let id: String
    let width: Width
    let tint: Tint
    /// It is among what the glance of its module calls for, when that is `waiting` or a `warning`. Not so what only stands beside it, such as a list.
    let isCalledFor: Bool
    /// A click on it, but not on a button in it, leads to the module's page.
    let opensPage: Bool
    /// All that the tile tells, in words. A tile that opens a page is one button for VoiceOver and is called this, so what is drawn
    /// on it has to be hidden from VoiceOver, all but its own buttons. Asked again whenever something it has read changes.
    let label: () -> String
    /// The user can be done with what it tells: the hub gives it a button for it. `nil` where they cannot. Then the section has its `closed`.
    let putAway: (() -> Void)?
    let content: (_ dismiss: @escaping () -> Void) -> AnyView

    public init(
        id: String, width: Width, tint: Tint, isCalledFor: Bool = true, opensPage: Bool, label: @escaping () -> String, putAway: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (_ dismiss: @escaping () -> Void) -> some View
    ) {
        self.id = id
        self.width = width
        self.tint = tint
        self.isCalledFor = isCalledFor
        self.opensPage = opensPage
        self.label = label
        self.putAway = putAway
        self.content = { AnyView(content($0)) }
    }

    /// A tile that only shows something. What is drawn on it is read out as it stands.
    public init(id: String, width: Width, tint: Tint, @ViewBuilder content: @escaping (_ dismiss: @escaping () -> Void) -> some View) {
        self.init(id: id, width: width, tint: tint, opensPage: false, label: { "" }, content: content)
    }
}
