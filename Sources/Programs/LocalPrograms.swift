import Foundation

/// The programs of the person at this Mac, and the little that one of them is told when the hub starts it.
public struct LocalPrograms: Sendable {
    private static let system = ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    /// Who and where the person is, and how this Mac reaches the network where that is not straight.
    private static let kept = [
        "USER", "LOGNAME", "LANG", "TMPDIR", "HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy", "NO_PROXY", "no_proxy",
        "NODE_EXTRA_CA_CERTS", "SSL_CERT_FILE", "SSL_CERT_DIR",
    ]

    /// In the home folder, where installers put programs.
    private static let own = [".local/bin", ".bun/bin", ".volta/bin", ".npm-global/bin"]
    /// The same for pnpm, yarn, mise, asdf, fnm and nix. They come last of all: what was found before they were known goes on being found there.
    private static let ownLater = [
        "Library/pnpm", "Library/pnpm/bin", ".local/share/pnpm", ".yarn/bin", ".config/yarn/global/node_modules/.bin", ".local/share/mise/shims", ".asdf/shims",
        "Library/Application Support/fnm/aliases/default/bin", ".local/share/fnm/aliases/default/bin", ".fnm/aliases/default/bin",
        ".nix-profile/bin", ".local/state/nix/profile/bin",
    ]

    public let home: URL
    private let environment: [String: String]
    /// Outside of the home folder. Only the system or its keeper writes there.
    private let places: [String], placesLater: [String]

    /// `places` stand in for those outside of the home folder, so that a test finds nothing of this Mac.
    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, environment: [String: String] = ProcessInfo.processInfo.environment, places: [String]? = nil
    ) {
        self.home = home
        self.environment = environment
        self.places = places ?? ["/opt/homebrew/bin", "/usr/local/bin"]
        placesLater = places == nil ? ["/etc/profiles/per-user/\(NSUserName())/bin", "/run/current-system/sw/bin", "/nix/var/nix/profiles/default/bin"] : []
    }

    /// An app that is started from the Dock has only the system's own `PATH`, so the usual places are looked through as well.
    /// `folder`, in the home folder, is one of the program's own, and the last to be looked at.
    public func find(_ name: String, orIn folder: String? = nil) -> URL? {
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        return (path + usual() + atHome(folder.map { [$0] } ?? [])).lazy.map { URL(filePath: $0).appending(path: name) }.first { file in
            let path = file.path(percentEncoded: false)
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
                && FileManager.default.isExecutableFile(atPath: path)
        }
    }

    /// The usual places, in the order in which they are looked through.
    private func usual() -> [String] { atHome(Self.own) + places + nodeFolders() + atHome(Self.ownLater) + placesLater }

    private func atHome(_ folders: [String]) -> [String] { folders.map { home.appending(path: $0).path(percentEncoded: false) } }

    /// Where `nvm` puts what `npm` installs, the newest first.
    private func nodeFolders() -> [String] {
        let versions = home.appending(path: ".nvm/versions/node")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: versions.path(percentEncoded: false))) ?? []
        return names.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { versions.appending(path: "\($0)/bin").path(percentEncoded: false) }
    }

    /// Nothing of the hub's own environment but what is named: a key in it would outrank the login of the program.
    public func environment(for program: URL, keeping names: [String] = []) -> [String: String] {
        var little = environment.filter { Self.kept.contains($0.key) || names.contains($0.key) }
        little["HOME"] = home.path(percentEncoded: false).withoutLastSlash
        // What it is written for, such as `node`, may lie beside it, or where another installer has put it.
        let beside = program.deletingLastPathComponent().path(percentEncoded: false).withoutLastSlash
        little["PATH"] = (Self.system + [beside] + usual().filter { $0 != beside }).joined(separator: ":")
        return little
    }
}

private extension String {
    var withoutLastSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
