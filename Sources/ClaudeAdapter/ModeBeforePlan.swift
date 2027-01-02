import Core
import Foundation
import HookRequests
import SystemWatch

/// How Claude worked before it planned, by its own record of the session: for a session whose hook has told nothing yet (`ClaudeModes`).
///
/// The record is undocumented (seen in 2.1.358): each word of the user, and a line of its own, has the mode at its top. So this is only a hint, and never
/// decides anything: the user does. A session that began with a plan has no other mode in it.
struct ModeBeforePlan {
    private static let name = Data(#""permissionMode""#.utf8)

    let mode: WorkMode?

    init(record path: String?) { mode = LinesFromTheEnd(of: path)?.last(with: Self.name, Self.mode).flatMap(WorkMode.init(claude:)) }

    /// One that is no planning. Only from the top of the line: in what a tool was given anything may stand. What a helper of the session does is not
    /// told of here.
    private static func mode(of line: Data) -> String? {
        guard let fields = JSONValue(parsing: line)?.object, fields["isSidechain"]?.bool != true, let mode = fields["permissionMode"]?.string else { return nil }
        return mode == "plan" ? nil : mode
    }
}
