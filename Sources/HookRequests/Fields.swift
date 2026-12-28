import Core
import Foundation
import VisibleText

extension PermissionRequest.Part {
    /// A field of a request, with what cannot be seen made visible.
    public init(field label: String, _ text: String) { self.init(label: label.visibleInLine, text: text.visible) }
}

extension String {
    /// A folder as it is usually written, with `~` for the home folder. `nil` for a path that does not say where it begins.
    public func folder(from home: URL) -> String? {
        guard hasPrefix("/") else { return nil }
        var home = home.path(percentEncoded: false)
        if home.hasSuffix("/") { home.removeLast() }
        return self == home || hasPrefix(home + "/") ? "~" + dropFirst(home.count) : self
    }
}
