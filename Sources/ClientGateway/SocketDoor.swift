import Activities
import Foundation
import Transport

/// Programs come in by a socket in a folder that only this user can enter.
public struct SocketDoor: ClientDoor {
    private let folder: SocketFolder

    public init(in folder: SocketFolder) { self.folder = folder }

    public func serve(_ answer: @escaping @Sendable (Client, ClientMessage) async -> ClientReply) async {
        guard let server = try? SocketServer(in: folder, asksSigner: true) else { return }
        // Side by side: one that waits for a press keeps nobody else waiting. Who hangs up no longer waits.
        var answering: [UUID: Task<Void, Never>] = [:]
        await withTaskCancellationHandler {
            for await event in server.events {
                switch event {
                case .received(let connection, let payload):
                    answering[connection.id] = Task {
                        let reply = await Self.reply(to: payload, from: connection.signer, answer)
                        _ = await connection.reply(ClientWire.write(reply))
                    }
                case .closed(let id): answering.removeValue(forKey: id)?.cancel()
                }
            }
        } onCancel: {
            server.stop()
        }
        answering.values.forEach { $0.cancel() }
    }

    /// A signed program is called what its signature says, whatever name it gives.
    static func reply(to payload: Data, from signer: CodeSigner?, _ answer: (Client, ClientMessage) async -> ClientReply) async -> ClientReply {
        guard let (message, name) = ClientWire.read(payload) else { return .refused(.notUnderstood) }
        let client = signer.map { Client.signed(team: $0.team, identifier: $0.identifier, name: $0.name) } ?? name.flatMap(Client.named)
        guard let client else { return .refused(.notUnderstood) }
        return await answer(client, message)
    }
}
