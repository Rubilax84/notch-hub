import Foundation
import RemoteHosts

/// Commands on other computers, each with an `ssh` of its own.
public struct SSHShell: RemoteShell {
    /// More than this is no answer.
    static let mostPrinted = 1_048_576

    private let ssh: SSHProgram
    public init(_ ssh: SSHProgram) { self.ssh = ssh }

    public func run(_ command: RemoteCommand, on host: RemoteHost, input: Data, within limit: Duration) async -> RemoteAnswer {
        guard let said = Self.file(with: input), let line = ssh.start(command, on: host, said: said) else { return .said(Data(), .unreached(nil)) }
        let late = Task {
            guard (try? await Task.sleep(for: limit)) != nil else { return false }
            line.giveUp()
            return true
        }
        return await withTaskCancellationHandler {
            var printed = Data()
            while printed.count <= Self.mostPrinted, let piece = await line.read() { printed += piece }
            late.cancel()
            let isLate = await late.value
            line.end()
            guard !isLate, !Task.isCancelled, printed.count <= Self.mostPrinted else { return .givenUp }
            return .said(printed, await line.ending())
        } onCancel: {
            line.end()
        }
    }

    /// An open file that nobody else can find: the program takes from it as fast as the connection goes, and it is gone with the program.
    private static func file(with input: Data) -> FileHandle? {
        let place = FileManager.default.temporaryDirectory.appending(path: "notch-hub-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: place) }
        guard FileManager.default.createFile(atPath: place.path(percentEncoded: false), contents: input, attributes: [.posixPermissions: 0o600]) else { return nil }
        return try? FileHandle(forReadingFrom: place)
    }
}
