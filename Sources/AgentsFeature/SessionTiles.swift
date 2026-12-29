import Core
import HubKit
import HubStyle

/// The sessions as the overview has them: each that waits on a tile of its own, the others together on one.
struct SessionTiles {
    static let waitingRoom = 2
    /// The more wait, the less room for the others, so that the tiles of other modules stay in sight.
    static func othersRoom(waiting: Int) -> Int { max(4 - waiting, 1) }

    let waiting: ArraySlice<SessionRow>
    let moreWaiting: Int
    /// The living first, as the rows come: those that rest are the ones there is no room for.
    let others: ArraySlice<SessionRow>
    let moreOthers: Int

    init(_ rows: [SessionRow]) {
        let waiting = rows.filter { $0.status == .waiting }, others = rows.filter { $0.status != .waiting }
        self.waiting = waiting.prefix(Self.waitingRoom)
        self.others = others.prefix(Self.othersRoom(waiting: waiting.count))
        moreWaiting = waiting.count - self.waiting.count
        moreOthers = others.count - self.others.count
    }

    /// `notes` tell what does not work. They stand below the sessions, or alone.
    @MainActor
    func tiles(notes: [String], open: @escaping (Session, _ dismiss: () -> Void) -> Void) -> [ModuleTile] {
        var tiles = waiting.map { row in
            ModuleTile(id: "waiting \(row.id.session.source.key) \(row.id.session.value) \(row.id.processID)", width: .full, tint: .waiting, opensPage: true, label: { row.waitingWords }) { dismiss in
                WaitingTile(row: row) { open(row.session, dismiss) }
            }
        }
        if moreWaiting > 0 {
            let words = "+\(moreWaiting) waiting"
            tiles.append(ModuleTile(id: "more waiting", width: .full, tint: .waiting, opensPage: true, label: { words }) { _ in MoreWaiting(words: words) })
        }
        if !others.isEmpty || !notes.isEmpty {
            let label = (["Sessions"] + (moreOthers > 0 ? ["\(moreOthers) more"] : []) + notes).joined(separator: ", ")
            tiles.append(ModuleTile(id: "others", width: .full, tint: SessionPage.tint, opensPage: true, label: { label }) { dismiss in
                OthersTile(rows: others, more: moreOthers, notes: notes) { open($0, dismiss) }
            })
        }
        return tiles
    }
}

private extension SessionRow {
    var waitingWords: String { "\(session.name), \(session.id.source.called) is waiting for you, \(project)" }
}
