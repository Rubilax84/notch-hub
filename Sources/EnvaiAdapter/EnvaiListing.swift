import Foundation
import Quarantine
import VisibleText

/// `envai watch --json`, version 1, and one thing of it, which envai's question has too. Described in envai's docs/scan.md.
struct EnvaiListing: Decodable {
    struct Asker: Decodable {
        let from: String
        let isAsLet: Bool
    }

    struct Left: Decodable {
        let path: String
        let why: String
    }

    struct Item: Decodable {
        struct Finding: Decodable {
            let file: String
            let inside: String?
            let line: Int?
            let says: String
            let means: String?
            let rule: String
            let text: String
        }

        let id: String
        let digest: String
        let original: String
        let isTaken: Bool
        let movedAt: String
        let timesBefore: Int
        let files: [String]
        let links: [String]
        let findings: [Finding]
    }

    static let version = 1

    let version: Int
    let asker: Asker?
    let quarantine: [Item]
    let left: [Left]

    /// `nil` for anything else than this version.
    init?(_ data: Data) {
        guard let read = try? JSONDecoder().decode(Self.self, from: data), read.version == Self.version else { return nil }
        self = read
    }
}

extension QuarantinedThing {
    init(_ item: EnvaiListing.Item, home: String) {
        self.init(
            id: item.id, digest: item.digest, name: URL(filePath: item.original).lastPathComponent.visibleInLine,
            place: item.original.shortened(from: home).visibleInLine, isTaken: item.isTaken, moved: try? Date(item.movedAt, strategy: .iso8601),
            timesBefore: item.timesBefore, files: item.files.map(\.visibleInLine), links: item.links.map(\.visibleInLine),
            findings: item.findings.map { Finding($0, home: home) }
        )
    }
}

extension LeftThing {
    init(_ left: EnvaiListing.Left, home: String) {
        self.init(place: left.path.shortened(from: home).visibleInLine, why: left.why.visibleInLine)
    }
}

/// What envai asks when a danger stops a start.
struct EnvaiStart: Decodable {
    struct File: Decodable {
        let path: String
        let findings: [EnvaiListing.Item.Finding]
    }

    let agent: String
    let folder: String
    let files: [File]
}

extension StoppedStart {
    init(_ start: EnvaiStart, id: UUID, home: String) {
        self.init(
            id: id, agent: start.agent.visibleInLine, folder: start.folder.shortened(from: home).visibleInLine,
            files: start.files.map { file in
                // The whole way to it stands above them.
                let name = URL(filePath: file.path).lastPathComponent
                return File(place: file.path.shortened(from: home).visibleInLine, findings: file.findings.map { .init($0, home: home, inside: name) })
            }
        )
    }
}

private extension QuarantinedThing.Finding {
    init(_ found: EnvaiListing.Item.Finding, home: String, inside: String? = nil) {
        self.init(
            file: (inside ?? found.inside ?? found.file.shortened(from: home)).visibleInLine, line: found.line, says: found.says.visibleInLine,
            means: found.means?.visibleInLine, text: found.text.visible
        )
    }
}

private extension String {
    /// `~` for the home folder.
    func shortened(from home: String) -> String { hasPrefix(home + "/") ? "~" + dropFirst(home.count) : self }
}
