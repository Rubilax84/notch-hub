@testable import HubKit
@testable import NotchShell
import SpokenWords

/// What every module owes the hub. Each module's tests ask this in each of its states; an empty answer means it keeps its word.
@MainActor
public enum ModuleContract {
    /// Beside the camera there is room for this many characters.
    static let room = 3
    /// The state is never cut, so what it is about has to have room beside it.
    static let mostOfState = 10

    public static func breaches(of module: HubModule) -> [String] {
        var breaches: [String] = []
        if module.name.isEmpty { breaches.append("it has no name") }
        if let glance = module.glance() {
            if glance.symbol.isEmpty { breaches.append("its glance has no symbol") }
            if (glance.words ?? "").isEmpty { breaches.append("its glance does not say what it is about where there is room") }
            if glance.label.isEmpty { breaches.append("its glance says nothing to VoiceOver") }
            for note in [glance.note, glance.progress?.note].compactMap(\.self) {
                if note.id.isEmpty || note.title.isEmpty { breaches.append("its note does not say what it is about") }
                if note.state.isEmpty || note.state.count > mostOfState { breaches.append("“\(note.state)” is no state in a word") }
            }
            if (glance.text ?? "").count > room { breaches.append("“\(glance.text ?? "")” does not fit beside the camera") }
        }
        if let attention = module.attention?.current() {
            if attention.title.isEmpty { breaches.append("its page has no title") }
            if attention.announcement.isEmpty { breaches.append("its page says nothing to VoiceOver") }
        }
        breaches += section(of: module)
        breaches += (module.happenings().map(\.spoken) + [module.attention?.current()?.spoken]).compactMap(\.self).flatMap(speech)
        let happenings = module.happenings(), names = happenings.map(\.what)
        if Set(names).count < names.count { breaches.append("two of its happenings are called the same: \(names)") }
        if happenings != module.happenings() { breaches.append("asked twice it tells of other happenings, so the notch would light up again and again") }
        if !happenings.isEmpty, module.glance() == nil { breaches.append("the notch would light up and say nothing") }
        if module.glance() != module.glance() || module.attention?.current() != module.attention?.current() {
            breaches.append("asked twice it answers differently, so the hub would never come to rest")
        }
        return breaches
    }

    /// What may be said aloud is short, whole without the names, and nothing that the voice could stumble over.
    private static func speech(_ spoken: Spoken) -> [String] {
        guard let phrase = spoken.phrase() else { return ["it has nothing to say of \(spoken.topic.rawValue)"] }
        return [phrase.named, phrase.bare].flatMap { text in
            let isPlain = text.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || $0.properties.numericType != nil || " .,-'".unicodeScalars.contains($0)) }
            return [
                text.isEmpty || text.last != "." ? "“\(text)” is no sentence" : nil, text.count > 170 ? "“\(text)” is too long to listen to" : nil,
                isPlain ? nil : "“\(text)” has signs that nobody can say",
            ].compactMap(\.self)
        }
    }

    private static func section(of module: HubModule) -> [String] {
        guard let section = module.section else { return [] }
        let tiles = section.tiles(), ids = tiles.map(\.id)
        var breaches: [String] = []
        if Set(ids).count < ids.count { breaches.append("two of its tiles have one id: \(ids)") }
        if ids != section.tiles().map(\.id) { breaches.append("asked twice it has other tiles, so they would never come to rest") }
        for tile in tiles where tile.opensPage {
            if section.page == nil { breaches.append("“\(tile.id)” leads to a page that is not there") }
            if tile.label().isEmpty { breaches.append("“\(tile.id)” is a button without words for VoiceOver") }
        }
        if section.closed == nil, tiles.contains(where: { $0.putAway != nil }) { breaches.append("what is put away of it cannot be had back") }
        if section.page != nil, !tiles.isEmpty, !tiles.contains(where: \.opensPage) { breaches.append("nothing leads to its page") }
        return breaches
    }

    /// A module that is turned off has to let go: its `run` ends soon after it is cancelled.
    public static func endsWhenCancelled(_ module: HubModule, within limit: Duration = .seconds(2)) async -> Bool {
        let run = Task { await module.run() }
        try? await Task.sleep(for: .milliseconds(20))
        run.cancel()
        return await withTaskGroup(of: Bool.self) { group in
            group.addTask { await run.value; return true }
            group.addTask { try? await Task.sleep(for: limit); return false }
            defer { group.cancelAll() }
            return await group.next() ?? false
        }
    }
}
