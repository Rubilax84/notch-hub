import NotchShell

/// Decides what stands at the camera: as a rule what matters most, and for a moment whoever has something new to tell.
struct Moments {
    static let length = Duration.seconds(5)

    /// By module: the notes that were told already. Forgotten once the module has nothing to say, so the same can happen again.
    private var told: [ObjectIdentifier: Set<String>] = [:]
    private var current: (id: String, of: ObjectIdentifier)?
    /// When what is told now is over.
    private(set) var ends: ContinuousClock.Instant?

    mutating func glance(_ voices: [(of: ObjectIdentifier, voice: Voice)], at now: ContinuousClock.Instant) -> Glance? {
        let speaking = Set(voices.filter { $0.voice.glance != nil }.map(\.of))
        told = told.filter { speaking.contains($0.key) }
        let news = voices.compactMap { of, voice in voice.glance.flatMap { glance in glance.note.flatMap { $0.stays ? nil : (of: of, glance: glance, id: $0.id) } } }
        if let ends, now >= ends || !news.contains(where: { $0.id == current?.id && $0.of == current?.of }) { (self.ends, current) = (nil, nil) }

        var front = Arbiter.glance(voices.map(\.voice))
        if front?.urgency == .waiting {
            // Nothing takes the place of what the user is waited for. The rest is in the hub all the same, and not told late.
            for new in news { told[new.of, default: []].insert(new.id) }
            (ends, current) = (nil, nil)
        } else {
            if current == nil, let new = news.first(where: { told[$0.of]?.contains($0.id) != true }) {
                told[new.of, default: []].insert(new.id)
                (current, ends) = ((new.id, new.of), now + Self.length)
            }
            if let current, let telling = news.first(where: { $0.id == current.id && $0.of == current.of }) {
                front = telling.glance
            } else if front?.note?.stays == false {
                front?.note = nil
            }
        }
        // A print goes on while an agent works: the line has a place of its own.
        if front?.progress == nil { front?.progress = voices.lazy.compactMap(\.voice.glance?.progress).first }
        return front
    }
}
