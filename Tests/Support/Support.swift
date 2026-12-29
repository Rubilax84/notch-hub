import Foundation
import Security

/// A folder of a test's own, gone with the test. Its path is short enough for a socket.
public final class ScratchFolder: Sendable {
    public let url = FileManager.default.temporaryDirectory
        .appending(path: "nh-" + UUID().uuidString.prefix(8), directoryHint: .isDirectory)

    public init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    public func file(_ name: String) -> URL { url.appending(path: name) }
}

/// The requirement that the process of the tests meets, written as `build-app.sh` writes it.
public func ownRequirement() throws -> String {
    var me: SecCode?, onDisk: SecStaticCode?, facts: CFDictionary?
    guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
          SecCodeCopyStaticCode(me, [], &onDisk) == errSecSuccess, let onDisk,
          SecCodeCopySigningInformation(onDisk, [], &facts) == errSecSuccess,
          let hash = (facts as? [CFString: Any])?[kSecCodeInfoUnique] as? Data
    else { throw CocoaError(.featureUnsupported) }
    return #"cdhash H"\#(hash.map { String(format: "%02x", $0) }.joined())""#
}

/// One that no process meets.
public let foreignRequirement = #"cdhash H"0000000000000000000000000000000000000000""#

/// Waits for something that other threads bring about. What a program has to be started for may take more `tries` on a busy Mac.
public func eventually(isolation: isolated (any Actor)? = #isolation, tries: Int = 2000, _ condition: () async throws -> Bool) async rethrows -> Bool {
    for _ in 0..<tries {
        if try await condition() { return true }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return false
}

/// A built hook, copied beside a requirement as the plugin has it, and run as an agent runs it.
public final class HelperRun: @unchecked Sendable { // set up before it runs, read after it has ended
    public let process = Process()
    public let input = Pipe()
    private let output = Pipe()
    private let errors = Pipe()

    /// `words` stand before the folder on its command line.
    public init(of program: String = "notch-hook", _ words: [String] = [], in folder: ScratchFolder, requirement: String?, environment: [String: String] = [:]) throws {
        let copy = folder.file(program)
        if !FileManager.default.fileExists(atPath: copy.path) {
            let built = Bundle(for: ScratchFolder.self).bundleURL.deletingLastPathComponent().appending(path: program)
            try FileManager.default.copyItem(at: built, to: copy)
        }
        try? FileManager.default.removeItem(at: folder.file("requirement.txt"))
        try requirement?.write(to: folder.file("requirement.txt"), atomically: true, encoding: .utf8)
        process.executableURL = copy
        process.arguments = words + [folder.url.path(percentEncoded: false)]
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        try process.run()
    }

    deinit { if process.isRunning { process.terminate() } }

    public func send(_ text: Data) {
        try? input.fileHandleForWriting.write(contentsOf: text)
        try? input.fileHandleForWriting.close()
    }

    /// What it printed on either output, once it has ended.
    public func result() async -> (printed: Data, complained: Data, status: Int32, wasKilled: Bool) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async { [self] in
                let printed = (try? output.fileHandleForReading.readToEnd()) ?? Data()
                let complained = (try? errors.fileHandleForReading.readToEnd()) ?? Data()
                process.waitForEnd()
                continuation.resume(returning: (printed, complained, process.terminationStatus, process.terminationReason == .uncaughtSignal))
            }
        }
    }
}
