import AppKit

/// The hand in place of the arrow, over what a click opens.
///
/// macOS lets only the app in use change the pointer, and SwiftUI's `pointerStyle` waits for a window with the keyboard. The closed hub is never
/// the one nor has the other. The window server lets an app do it all the same once it is asked to, by a private function: without it the arrow stays.
@MainActor
struct PointingHand {
    static let shared = PointingHand()

    init?(library: String = SkyLight.path) {
        guard let library = SkyLight(path: library),
              let connection = library.find("SLSMainConnectionID", as: (@convention(c) () -> Int32).self),
              let set = library.find("SLSSetConnectionProperty", as: (@convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32).self),
              set(connection(), connection(), "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
        else { return nil }
    }

    func show(_ isShown: Bool) { (isShown ? NSCursor.pointingHand : .arrow).set() }
}

/// Whether the pointer is over words that a click opens. It says so only when that changes: the arrow is given back once, and never to another app's pointer.
@MainActor
final class PointerOverWords {
    private let show: (Bool) -> Void
    private var isThere = false

    init(show: @escaping (Bool) -> Void) { self.show = show }

    func moved(isThere: Bool) {
        guard isThere != self.isThere else { return }
        self.isThere = isThere
        show(isThere)
    }
}
