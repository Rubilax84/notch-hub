import Activities
import Foundation

/// Brings a press to the program that listens, or keeps it until it does.
@MainActor
final class PressDesk {
    private struct Listener { let key: UUID, answer: CheckedContinuation<ClientReply, Never> }

    static let mostKept = 4

    private var listeners: [ActivityBoard.Entry.ID: Listener] = [:]
    private var kept: [ActivityBoard.Entry.ID: [String]] = [:]

    func press(_ button: String, in id: ActivityBoard.Entry.ID) {
        if let listener = listeners.removeValue(forKey: id) { return listener.answer.resume(returning: .pressed(button)) }
        // Pressed again because nothing has happened yet, it is still one press.
        guard kept[id, default: []].count < Self.mostKept, kept[id]?.last != button else { return }
        kept[id, default: []].append(button)
    }

    /// The next press. `.ended` once the activity is over, somebody else listens in its place, or the program has hung up.
    func next(in id: ActivityBoard.Entry.ID) async -> ClientReply {
        if let first = kept[id]?.first {
            kept[id]!.removeFirst()
            return .pressed(first)
        }
        let key = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { answer in
                if Task.isCancelled { return answer.resume(returning: .ended) }
                listeners.updateValue(Listener(key: key, answer: answer), forKey: id)?.answer.resume(returning: .ended)
            }
        } onCancel: {
            Task { @MainActor in
                if self.listeners[id]?.key == key { self.listeners.removeValue(forKey: id)?.answer.resume(returning: .ended) }
            }
        }
    }

    /// All others are over.
    func keep(where isThere: (ActivityBoard.Entry.ID) -> Bool) {
        kept = kept.filter { isThere($0.key) && !$0.value.isEmpty }
        for (id, listener) in listeners where !isThere(id) {
            listeners[id] = nil
            listener.answer.resume(returning: .ended)
        }
    }
}
