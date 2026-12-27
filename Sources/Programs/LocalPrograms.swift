import Foundation

/// The programs of the person at this Mac, and the little that one of them is told when the hub starts it.
public struct LocalPrograms: Sendable {
    private static let system = ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    /// Who and where the person is, and how this Mac reaches the network where that is not straight.
    private static let kept = [
        "USER", "LOGNAME", "LANG", "TMPDIR", "HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy", "NO_PROXY", "no_proxy",
        "NODE_EXTRA_CA_CERTS", "SSL_CERT_FILE", "SSL_CERT_DIR",
    ]

    public let home: URL
    private let environment: [String: String]
    private let places: [String]

    /// `places` are looked through after `PATH` and the home folder.
    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, environment: [String: String] = ProcessInfo.processInfo.environment,
        places: [String] = ["/opt/homebrew/bin", "/usr/local/bin"]
    ) {
        self.home = home
        self.environment = environment
        self.places = places
    }

    /// An app that is started from the Dock has only the system's own `PATH`, so the usual places are looked through as well.
    public func find(_ name: String) -> URL? {
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        let own = [".local/bin", ".bun/bin", ".volta/bin", ".npm-global/bin"].map { home.appending(path: $0).path(percentEncoded: false) }
        return (path + own + places + nodeFolders()).lazy.map { URL(filePath: $0).appending(path: name) }.first { file in
            let path = file.path(percentEncoded: false)
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
                && FileManager.default.isExecutableFile(atPath: path)
        }
    }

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
        // What it is written for, such as `node`, may lie beside it.
        little["PATH"] = (Self.system + [program.deletingLastPathComponent().path(percentEncoded: false).withoutLastSlash]).joined(separator: ":")
        return little
    }
}

private extension String {
    var withoutLastSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
