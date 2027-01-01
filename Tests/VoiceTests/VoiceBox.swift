import Foundation
import TestSupport
@testable import notch_voice

/// `notch-voice` as it lies in the app, with its libraries and data where this Mac has them.
final class VoiceBox: Sendable {
    static let parts = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../voice-parts", directoryHint: .isDirectory).standardized
    static let model = parts.appending(path: "kokoro-v1.0-half.onnx")
    static let digest = "70857d9646498bd2886f6cd055bf08c3be001ce8b2af59f073f77b6692f2a34c"
    static let hasParts = FileManager.default.fileExists(atPath: parts.appending(path: "lib").path)
    static let hasModel = hasParts && FileManager.default.fileExists(atPath: model.path)

    let scratch: ScratchFolder
    let program: URL
    var contents: URL { scratch.url.appending(path: "Contents", directoryHint: .isDirectory) }

    init() throws {
        scratch = try ScratchFolder()
        let files = FileManager.default
        let contents = scratch.url.appending(path: "Contents", directoryHint: .isDirectory)
        program = contents.appending(path: "Helpers/notch-voice")
        for folder in ["Helpers", "Resources"] { try files.createDirectory(at: contents.appending(path: folder), withIntermediateDirectories: true) }
        try files.copyItem(at: Bundle(for: ScratchFolder.self).bundleURL.deletingLastPathComponent().appending(path: "notch-voice"), to: program)
        try files.createSymbolicLink(at: contents.appending(path: "Frameworks"), withDestinationURL: Self.parts.appending(path: "lib"))
        try files.createSymbolicLink(at: contents.appending(path: "Resources/voice"), withDestinationURL: Self.parts.appending(path: "data"))
    }

    /// Starts it, and lets a test talk to it line by line.
    func run(_ arguments: [String]) throws -> VoiceRun { try VoiceRun(program, arguments) }
}

final class VoiceRun: @unchecked Sendable { // used by one test
    let process = Process()
    private let input = Pipe(), output = Pipe()

    init(_ program: URL, _ arguments: [String]) throws {
        process.executableURL = program
        process.arguments = arguments
        process.environment = [:]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
    }

    deinit { if process.isRunning { process.terminate() } }

    func say(_ text: String) { try? input.fileHandleForWriting.write(contentsOf: Data((text + "\n").utf8)) }
    func hangUp() { try? input.fileHandleForWriting.close() }

    /// The next line it says, or `nil` at its end.
    func line() async -> String? {
        await withCheckedContinuation { continuation in
            Thread.detachNewThread { [self] in
                var line: [UInt8] = [], byte: UInt8 = 0
                while read(output.fileHandleForReading.fileDescriptor, &byte, 1) == 1, byte != UInt8(ascii: "\n") { line.append(byte) }
                continuation.resume(returning: line.isEmpty ? nil : String(decoding: line, as: UTF8.self))
            }
        }
    }

    func status() async -> Int32 {
        await withCheckedContinuation { continuation in
            Thread.detachNewThread { [self] in
                process.waitForEnd()
                continuation.resume(returning: process.terminationReason == .exit ? process.terminationStatus : -process.terminationStatus)
            }
        }
    }
}
