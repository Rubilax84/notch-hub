import Synchronization

/// The samples on their way to the speaker. They are taken by the thread of the sound, which must never wait, so there is no lock here.
final class Tape: @unchecked Sendable {
    /// From full to silent within 20 ms: shorter and it clicks.
    static let fade = Sound.rate / 50

    private let samples: [Float]
    private let lead: Int, tail: Int
    private let isLeaving = Atomic(false)
    /// These two are only for the thread that reads.
    private var position = 0
    private var fadeBegan: Int?

    /// `lead` and `tail` are silence in front and behind, in samples. The tail is there for what is still on its way when all was read.
    init(_ sound: Sound, lead: Int, tail: Int) { (samples, self.lead, self.tail) = (sound.samples, lead, tail) }

    /// From any thread: what is left fades away.
    func letGo() { isLeaving.store(true, ordering: .relaxed) }

    /// Fills `room` with what comes next, and with silence behind the end. Whether all was read, with the tail.
    func read(into room: UnsafeMutableBufferPointer<Float>) -> Bool {
        if fadeBegan == nil, isLeaving.load(ordering: .relaxed) { fadeBegan = position }
        for index in room.indices {
            let at = position - lead
            room[index] = (samples.indices.contains(at) ? samples[at] : 0) * volume()
            position += 1
        }
        return position >= (fadeBegan.map { min($0 + Self.fade, lead + samples.count) } ?? lead + samples.count) + tail
    }

    private func volume() -> Float { fadeBegan.map { max(0, 1 - Float(position - $0) / Float(Self.fade)) } ?? 1 }
}
