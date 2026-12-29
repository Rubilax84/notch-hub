import Foundation
import Programs
import TestSupport

/// A home folder of a test's own, with programs made of shell scripts. None of the real ones can be found from it.
struct FakeHome {
    let folder: ScratchFolder
    var url: URL { folder.url }

    init() throws {
        folder = try ScratchFolder()
        try make("bin")
    }

    func make(_ path: String) throws { try FileManager.default.createDirectory(at: folder.file(path), withIntermediateDirectories: true) }
    func write(_ path: String, _ text: String) throws { try Data(text.utf8).write(to: folder.file(path)) }
    func read(_ path: String) -> String? { try? String(contentsOf: folder.file(path), encoding: .utf8) }

    /// As Codex does with the first session of a day.
    func useCodex(_ days: Int = 0) throws { try make(".codex/sessions/" + dayFolder(days)) }

    func setAge(_ path: String, days: Double) throws {
        try FileManager.default.setAttributes([.modificationDate: Date.now - days * 86_400], ofItemAtPath: folder.file(path).path)
    }

    func program(_ name: String, _ script: String, in place: String = "bin") throws {
        try make(place)
        try write("\(place)/\(name)", "#!/bin/sh\n\(script)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.file("\(place)/\(name)").path)
    }

    /// A question to another program than the one a test asks.
    func sibling(_ script: String) throws -> ProgramCall {
        try program("sibling", script)
        return ProgramCall(folder.file("bin/sibling"), [], environment: ["HOME": url.path, "PATH": "/usr/bin:/bin"], within: .seconds(20))
    }

    func programs(_ environment: [String: String] = [:]) -> LocalPrograms {
        LocalPrograms(home: url, environment: ["PATH": folder.file("bin").path].merging(environment) { $1 }, places: [])
    }
}

/// Prints exactly this.
func printing(_ text: String) -> String { "cat <<'END'\n\(text)\nEND" }

func isRunning(_ process: Int32) -> Bool { kill(process, 0) == 0 }
