import Announcing
import NotchShell

/// Brings what the hub tells to whoever says it aloud.
@MainActor
final class VoiceAudience: HubAudience {
    private let announcer: Announcer

    init(_ announcer: Announcer) { self.announcer = announcer }

    func hear(_ news: HubNews) {
        let card = news.signal.attention.flatMap { attention in attention.spoken.map { Telling.card(attention.id.uuidString, $0) } }
        announcer.hear(news.new.compactMap(Telling.init), of: [card].compactMap(\.self) + news.signal.happenings.compactMap(Telling.init), isSeen: news.isSeen)
    }

    func opened() { announcer.hush() }
    func clicked() { announcer.clicked() }
}

private extension Telling {
    init?(_ happening: Happening) {
        guard let spoken = happening.spoken else { return nil }
        self = .happening(happening.what, spoken, weight: happening.weight.rawValue)
    }
}
