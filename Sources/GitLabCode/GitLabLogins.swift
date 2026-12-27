import CodeHosts
import Foundation
import HostPrograms
import Programs

/// The login of GitLab's own program at gitlab.com. It knows one for each host.
public struct GitLabLogins: Sendable {
    /// Where the program keeps what belongs to it, the older place last.
    private static let folders = ["Library/Application Support/glab-cli", ".config/glab-cli"]

    private let programs: LocalPrograms
    private let limit: Duration

    public init(programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(15)) {
        self.programs = programs
        self.limit = limit
    }

    /// Starts nothing. For someone who has never used it there is none: starting it would leave its folder behind.
    /// The file is only seen to be there, and never opened.
    public func all() -> [GitLabLogin] {
        guard let program = programs.find("glab"), Self.folders.contains(where: { folder in
            FileManager.default.fileExists(atPath: programs.home.appending(path: folder + "/config.yml").path(percentEncoded: false))
        }) else { return [] }
        var environment = programs.environment(for: program)
        environment["NO_PROMPT"] = "1"
        environment["GLAB_CHECK_UPDATE"] = "false"
        environment["GLAB_SEND_TELEMETRY"] = "false" // it would count what the person has not done
        return [GitLabLogin(program: HostProgram(program, environment: environment, limit: limit))]
    }
}
