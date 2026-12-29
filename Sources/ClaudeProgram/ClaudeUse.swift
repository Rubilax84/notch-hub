import Foundation
import Programs

extension ClaudeProfile {
    /// Somebody has written to Claude with this login lately, or it to them. What the hub itself asks leaves neither behind.
    public var isInUse: Bool {
        let projects = folder.appending(path: "projects")
        return RecentUse.wrote(folder.appending(path: "history.jsonl"))
            || RecentUse.names(in: projects).contains { RecentUse.wrote(in: projects.appending(path: $0), ending: ".jsonl") }
    }
}
