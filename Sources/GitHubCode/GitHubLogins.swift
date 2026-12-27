import CodeHosts
import Foundation
import HostPrograms
import Programs

/// The logins of GitHub's own program. It keeps each in a folder: `~/.config/gh`, and by custom `~/.config/gh-<profile>` for others.
public struct GitHubLogins: Sendable {
    private let programs: LocalPrograms
    private let limit: Duration

    public init(programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(15)) {
        self.programs = programs
        self.limit = limit
    }

    /// Starts nothing. That a folder holds a login is seen from the name of a file in it, which is never opened.
    public func all() -> [GitHubLogin] {
        guard let program = programs.find("gh") else { return [] }
        let config = programs.home.appending(path: ".config")
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: config.path(percentEncoded: false))) ?? []).sorted()
        return names.filter { $0 == "gh" || $0.hasPrefix("gh-") }.compactMap { name in
            let folder = config.appending(path: name).path(percentEncoded: false)
            guard FileManager.default.fileExists(atPath: folder + "/hosts.yml") else { return nil }
            var environment = programs.environment(for: program)
            environment["GH_CONFIG_DIR"] = folder
            environment["GH_PROMPT_DISABLED"] = "1"
            environment["GH_NO_UPDATE_NOTIFIER"] = "1"
            let profile = name.dropFirst("gh-".count)
            return GitHubLogin(
                profile: profile.isEmpty ? nil : String(profile),
                program: HostProgram(program, environment: environment, signedOutCode: 4, limit: limit)
            )
        }
    }
}
