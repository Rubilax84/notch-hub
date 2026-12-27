import CodeHosts
import Foundation
import Programs
import TestSupport

/// A home folder with a program in it that answers as a host's does. Every name in the answers is invented.
struct FakeHosts {
    let folder: ScratchFolder
    var programs: LocalPrograms { LocalPrograms(home: folder.url, environment: ["PATH": folder.file("bin").path, "GH_TOKEN": "x", "GITLAB_TOKEN": "x"], places: []) }

    init() throws {
        folder = try ScratchFolder()
        try write("bin/.keep", "")
    }

    func write(_ path: String, _ text: String) throws {
        let file = folder.file(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func program(_ name: String, _ script: String) throws {
        try write("bin/\(name)", "#!/bin/sh\n\(script)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.file("bin/\(name)").path)
    }

    /// `answers`: a piece of the question, and the answer to it. The first that fits is given. What was asked is kept, one question on a line.
    func program(_ name: String, answers: [(String, String)]) throws {
        let id = UUID().uuidString.prefix(8)
        for (index, answer) in answers.enumerated() { try write("\(id)-\(index)", answer.1) }
        let cases = answers.enumerated().map { "*'\($1.0)'*) cat \"$HOME/\(id)-\($0)\"; grep -q '^HTTP/2.0 2' \"$HOME/\(id)-\($0)\" || exit 1 ;;" }
        try program(name, """
            words=$(printf '%s ' "$@" | tr '\\n' ' '); echo "$words| $GH_CONFIG_DIR" >> "$HOME/asked" # at once: others may be asked now too
            case "$*" in
            \(cases.joined(separator: "\n"))
            *) exit 7 ;;
            esac
            """)
    }

    var asked: [String] {
        ((try? String(contentsOf: folder.file("asked"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }
}

/// As both programs print it: the first line ends in another way than the others.
func reply(_ body: String, status: Int = 200, headers: [String] = []) -> String {
    "HTTP/2.0 \(status) Words\n" + (["Content-Type: application/json"] + headers).map { $0 + "\r\n" }.joined() + "\r\n" + body
}

func at(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

extension CodeAnswer {
    var report: CodeReport? { if case .told(let report) = self { report } else { nil } }
}
