import NotchShell
import Reaching

/// Brings what the hub tells to whoever tells it on the phone. Whoever opens the hub or clicks in it is at the Mac, and that the Mac knows.
@MainActor
final class PhoneAudience: HubAudience {
    private let reacher: Reacher

    init(_ reacher: Reacher) { self.reacher = reacher }

    func hear(_ news: HubNews) {
        let card = news.signal.attention.flatMap { card in card.phone.map { Notice(about: card.spoken?.subject ?? card.id.uuidString, $0, isCard: true) } }
        reacher.hear(new: news.new.compactMap(Notice.init), all: [card].compactMap(\.self) + news.signal.happenings.compactMap(Notice.init))
    }

    func opened() {}
    func clicked() {}
}

private extension Notice {
    /// By its subject a card and the list are about one session.
    init?(_ happening: Happening) {
        guard let fact = happening.phone else { return nil }
        self.init(about: happening.spoken?.subject ?? happening.what, fact, began: happening.began)
    }
}

private extension Happening {
    /// `nil` where nobody tells, as 0 does.
    var began: Double? { if case .began(let moment) = time, moment > 0 { moment } else { nil } }
}
