import Foundation
import Quarantine
import Synchronization
import Transport

/// Where envai asks back before it puts something back, and leaves its notices. Any program of the user can have envai ask, so only what
/// the user has just clicked on is allowed, exactly as it was shown; everything else is denied at once.
final class AskingDoor: Sendable {
    private struct Question: Decodable {
        let version: Int
        let kind: String
        let item: EnvaiListing.Item?
    }

    private struct State {
        var isOpen = false
        /// By id: a second click may come before envai has asked about the first.
        var wanted: [String: QuarantinedThing] = [:]
    }

    private let folder: SocketFolder
    private let home: String
    /// Whether the hub is anywhere on the screen.
    private let canShow: @Sendable () async -> Bool
    private let state = Mutex(State())

    init(in folder: SocketFolder, home: String, canShow: @escaping @Sendable () async -> Bool) {
        self.folder = folder
        self.home = home
        self.canShow = canShow
    }

    var isOpen: Bool { state.withLock { $0.isOpen } }

    /// Until it is cancelled. Ends at once when the door cannot be opened.
    func answer(onNotice: @escaping @Sendable () -> Void) async {
        guard let server = try? SocketServer(in: folder) else { return }
        state.withLock { $0.isOpen = true }
        await withTaskCancellationHandler {
            for await event in server.events {
                guard case .received(let connection, let payload) = event else { continue }
                if let answer = await answer(to: payload, onNotice) { _ = await connection.reply(Data(answer.utf8)) } else { connection.close() }
            }
        } onCancel: {
            server.stop()
        }
        state.withLock { $0.isOpen = false }
    }

    /// While `work` runs, a question about `thing` is answered with yes.
    func wanting<Result>(_ thing: QuarantinedThing, _ work: () async -> Result) async -> Result {
        state.withLock { $0.wanted[thing.id] = thing }
        defer { state.withLock { $0.wanted[thing.id] = nil } }
        return await work()
    }

    /// `nil` for what is not understood: no answer is no yes, and envai tells its notice in another way.
    private func answer(to payload: Data, _ onNotice: () -> Void) async -> String? {
        guard let question = try? JSONDecoder().decode(Question.self, from: payload), question.version == EnvaiListing.version else { return nil }
        switch question.kind {
        case "restore":
            guard let item = question.item else { return nil }
            return takes(QuarantinedThing(item, home: home)) ? #"{"version":1,"answer":"allow"}"# : #"{"version":1,"answer":"deny"}"#
        case "notice":
            guard await canShow() else { return nil }
            onNotice()
            return #"{"version":1,"shown":true}"#
        default: return nil
        }
    }

    /// Once: a second question about the same is another one.
    private func takes(_ thing: QuarantinedThing) -> Bool {
        state.withLock { state in
            guard state.wanted[thing.id] == thing else { return false }
            state.wanted[thing.id] = nil
            return true
        }
    }
}
