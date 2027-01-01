/// Whom the shell tells what the user does, and whether there is room for the hub.
@MainActor
final class ShellListener {
    let room: (Bool) -> Void
    let opened: () -> Void
    let closed: () -> Void
    let words: (_ note: String, _ visit: HubVisit) -> Bool
    private var hasRoom = false

    init(room: @escaping (Bool) -> Void, opened: @escaping () -> Void, closed: @escaping () -> Void, words: @escaping (_ note: String, _ visit: HubVisit) -> Bool) {
        (self.room, self.opened, self.closed, self.words) = (room, opened, closed, words)
    }

    /// Each change once.
    func tell(hasRoom: Bool) {
        guard hasRoom != self.hasRoom else { return }
        self.hasRoom = hasRoom
        room(hasRoom)
    }
}
