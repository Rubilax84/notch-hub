import AppKit

/// A layer above all Spaces. What is held there stays in its place on the glass while the Spaces slide beneath it.
///
/// macOS has no public way to do this: `canJoinAllSpaces` and `stationary` still let a window travel with a swipe.
/// The functions are private, so they are looked up at run time. Without them the window stays an ordinary one.
@MainActor
final class ScreenLayer {
    static let shared = ScreenLayer()

    /// Above the Spaces of apps, which are at 0, and below the login window and the lock screen, from 200:
    /// the names of sessions must not be seen on a locked Mac.
    static let level: Int32 = 1
    private static let library = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

    private let functions: Functions
    private let connection: Int32
    private let space: UInt64

    init?(library: String = ScreenLayer.library) {
        guard let functions = Functions(library: library) else { return nil }
        let connection = functions.connection()
        // Any other kind makes Finder draw the desktop's icons in it.
        let space = functions.create(connection, 1, nil)
        guard space != 0 else { return nil }
        _ = functions.setLevel(connection, space, Self.level)
        self.functions = functions
        self.connection = connection
        self.space = space
        show()
    }

    /// The window has to be on screen already. It stays held when it is moved, hidden and shown again.
    func hold(_ window: NSWindow) {
        let everyKind: Int32 = 7
        _ = functions.move(connection, space, [window.windowNumber] as CFArray, everyKind)
    }

    func show() { functions.show(connection, [space] as CFArray) }
    func hide() { functions.hide(connection, [space] as CFArray) }

    /// Gives its windows back to the ordinary Spaces. The window server does the same when the app ends.
    func destroy() { functions.destroy(connection, space) }
}

private struct Functions {
    let connection: @convention(c) () -> Int32
    let create: @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    let setLevel: @convention(c) (Int32, UInt64, Int32) -> Int32
    let move: @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
    let show: @convention(c) (Int32, CFArray) -> Void
    let hide: @convention(c) (Int32, CFArray) -> Void
    let destroy: @convention(c) (Int32, UInt64) -> Void

    /// All of them or none.
    init?(library: String) {
        guard let handle = dlopen(library, RTLD_LAZY) else { return nil }
        func find<F>(_ name: String, as type: F.Type) -> F? { dlsym(handle, name).map { unsafeBitCast($0, to: type) } }
        guard let connection = find("SLSMainConnectionID", as: (@convention(c) () -> Int32).self),
              let create = find("SLSSpaceCreate", as: (@convention(c) (Int32, Int32, CFDictionary?) -> UInt64).self),
              let setLevel = find("SLSSpaceSetAbsoluteLevel", as: (@convention(c) (Int32, UInt64, Int32) -> Int32).self),
              let move = find("SLSSpaceAddWindowsAndRemoveFromSpaces", as: (@convention(c) (Int32, UInt64, CFArray, Int32) -> Int32).self),
              let show = find("SLSShowSpaces", as: (@convention(c) (Int32, CFArray) -> Void).self),
              let hide = find("SLSHideSpaces", as: (@convention(c) (Int32, CFArray) -> Void).self),
              let destroy = find("SLSSpaceDestroy", as: (@convention(c) (Int32, UInt64) -> Void).self)
        else { return nil }
        self.connection = connection
        self.create = create
        self.setLevel = setLevel
        self.move = move
        self.show = show
        self.hide = hide
        self.destroy = destroy
    }
}
