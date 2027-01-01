import CoreGraphics
import Foundation

/// What macOS says of the user's session, and how a locked screen shows in it. That is not in the public documentation, so it stands here alone.
public enum MacSession {
    /// Posted to everybody when the screen is locked.
    public static let screenIsLocked = Notification.Name("com.apple.screenIsLocked")

    /// `nil` for a session that is on no screen at all.
    public static func current() -> [String: Any]? { CGSessionCopyCurrentDictionary() as? [String: Any] }

    public static func isLocked(_ session: [String: Any]?) -> Bool { session?["CGSSessionScreenIsLocked"] as? Bool == true }
}
