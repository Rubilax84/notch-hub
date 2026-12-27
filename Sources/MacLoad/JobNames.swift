import Darwin
import Foundation

/// What a job is called. Its arguments are never read: they may hold secrets.
enum JobNames {
    /// The app's name for an app, the file's for anything else. A file that is only called after its version tells nothing.
    static func name(path: String?, command: String) -> String {
        guard let path else { return command }
        let parts = path.split(separator: "/")
        if let app = parts.first(where: { $0.hasSuffix(".app") }) { return String(app.dropLast(4)) }
        guard let file = parts.last, file.contains(where: \.isLetter) else { return command }
        return String(file)
    }
}

/// Finds the project a job works in: the nearest folder upwards that is a repository.
struct ProjectFinder {
    let home: String
    let exists: (String) -> Bool

    /// macOS asks the user before an app may look into these, or they may be on a disk that does not answer.
    private var closed: [String] {
        ["Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures"].map { home + "/" + $0 } + ["/Volumes", "/Network"]
    }

    func project(of folder: String?) -> String? {
        guard let folder, !closed.contains(where: { folder == $0 || folder.hasPrefix($0 + "/") }) else { return nil }
        var parts = folder.split(separator: "/")
        // A repository of the home folder itself holds settings, not a project.
        while let name = parts.last, case let path = "/" + parts.joined(separator: "/"), path != home {
            if exists(path + "/.git") { return String(name) }
            parts.removeLast()
        }
        return nil
    }
}

extension JobMeter.Reader {
    static func ofThisMac() -> Self {
        let list = ProcessList()
        let projects = ProjectFinder(home: NSHomeDirectory()) { access($0, F_OK) == 0 }
        let ticksPerSecond = Double(sysconf(_SC_CLK_TCK))
        return Self(
            processes: list.read,
            allTime: { CoreTicks.ofAllCores().map { Double($0.reduce(0) { $0 + $1.busy }) / ticksPerSecond } },
            name: { JobNames.name(path: ProcessList.path(of: $0.id), command: $0.command) },
            project: { projects.project(of: ProcessList.folder(of: $0.id)) }
        )
    }
}
