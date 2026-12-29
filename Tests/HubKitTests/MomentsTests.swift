@testable import HubKit
import NotchShell
import Testing

struct MomentsTests {
    private final class Key {}
    private let a = Key(), b = Key(), start = ContinuousClock.now

    private func voice(_ key: Key, _ urgency: Glance.Urgency?, _ note: String? = nil, stays: Bool = false, _ progress: Double? = nil) -> (of: ObjectIdentifier, voice: Voice) {
        let glance = urgency.map { Glance(urgency: $0, symbol: "\($0)", color: .red, label: "x", note: note.map { .init(id: $0, title: $0, state: "Done", color: .red, stays: stays) }, progress: progress.map { .init($0, .red, id: "work", title: "Work") }) }
        return (ObjectIdentifier(key), Voice(glance: glance))
    }

    @Test func newsAreToldForAMomentAndOnce() {
        var moments = Moments()
        let voices = [voice(a, .ongoing), voice(b, .news, "failed")]
        #expect(moments.glance(voices, at: start)?.note?.id == "failed" && moments.ends == start + .seconds(5))
        #expect(moments.glance(voices, at: start + .seconds(4))?.symbol == "news" && moments.ends == start + .seconds(5))
        let after = moments.glance(voices, at: start + .seconds(5))
        #expect(after?.symbol == "ongoing" && after?.note == nil && moments.ends == nil)
        #expect(moments.glance([voice(b, .news, "failed")], at: start + .seconds(6))?.note == nil)
    }

    @Test func oneAfterTheOther() {
        var moments = Moments()
        let voices = [voice(a, .ongoing, "one"), voice(b, .warning, "two")]
        #expect([0, 5, 10].map { moments.glance(voices, at: start + .seconds($0))?.note?.id } == ["one", "two", nil])
    }

    @Test func whatIsOverIsNotToldToTheEnd() {
        var moments = Moments()
        _ = moments.glance([voice(a, .ongoing), voice(b, .news, "failed")], at: start)
        #expect(moments.glance([voice(a, .ongoing), voice(b, nil)], at: start + .seconds(1))?.symbol == "ongoing" && moments.ends == nil)
        #expect(moments.glance([voice(a, .ongoing), voice(b, .news, "failed")], at: start + .seconds(2))?.note?.id == "failed", "it has happened again")
    }

    @Test func whoWaitsIsNotInterrupted() {
        var moments = Moments()
        _ = moments.glance([voice(b, .news, "early")], at: start)
        let waiting = voice(a, .waiting, "asks", stays: true)
        for second in [1, 100] { #expect(moments.glance([voice(b, .news, "late"), waiting], at: start + .seconds(second))?.note?.id == "asks") }
        #expect(moments.ends == nil && moments.glance([voice(b, .news, "late")], at: start + .seconds(101))?.note == nil)
    }

    @Test func theLineIsThereBesideOthers() {
        var moments = Moments()
        #expect(moments.glance([voice(a, .ongoing), voice(b, .ongoing, nil, 0.4)], at: start)?.progress?.share == 0.4)
        #expect(moments.glance([voice(a, .waiting, nil, 0.1), voice(b, .ongoing, nil, 0.4)], at: start)?.progress?.share == 0.1)
        #expect(moments.glance([voice(a, nil)], at: start) == nil)
    }
}
