import Foundation
import Quarantine
import Synchronization
import Transport

/// Where envai asks back before it puts something back, asks about a start it has stopped, and leaves its notices. Any program of the user can have envai ask, so only what
/// the user has just clicked on is put back, exactly as it was shown; everything else is denied at once.
final class AskingDoor: Sendable {
    private struct Question: Decodable {
        let version: Int
        let kind: String
        let item: EnvaiListing.Item?
        let start: EnvaiStart?
    }

    private enum Answer {
        case now(String)
        /// By the desk, once the user has clicked.
        case later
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
    /// For the starts that wait for the user.
    let desk = StartDesk()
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
                switch event {
                case .closed(let id): desk.closed(id)
                case .received(let connection, let payload):
                    switch await answer(to: payload, from: connection, onNotice) {
                    case .now(let answer): _ = await connection.reply(Data(answer.utf8))
                    case .later: break
                    case .none: connection.close()
                    }
                }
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

    static func answer(_ isAllowed: Bool) -> String { isAllowed ? #"{"version":1,"answer":"allow"}"# : #"{"version":1,"answer":"deny"}"# }

    /// `nil` for what is not understood: no answer is no yes, and envai tells its notice in another way.
    private func answer(to payload: Data, from connection: any Connection, _ onNotice: () -> Void) async -> Answer? {
        guard let question = try? JSONDecoder().decode(Question.self, from: payload), question.version == EnvaiListing.version else { return nil }
        switch question.kind {
        case "restore":
            guard let item = question.item else { return nil }
            return .now(Self.answer(takes(QuarantinedThing(item, home: home))))
        case "start":
            guard let start = question.start, await canShow() else { return nil }
            return desk.takes(StoppedStart(start, id: connection.id, home: home), on: connection) ? .later : nil
        case "notice":
            guard await canShow() else { return nil }
            onNotice()
            return .now(#"{"version":1,"shown":true}"#)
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
