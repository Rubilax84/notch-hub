import Foundation

/// The messages of a line, one after the other, for as long as the other side keeps to the rules.
struct FrameReader {
    /// Many times what a helper with every place taken has to say.
    private static let framesInAMinute = 1000
    private static let bytesInAMinute = 64 * 1_048_576

    private let line: any RemoteLine
    private let clock: LinkClock
    private var parser = RemoteFrameParser()
    private var frames: Allowance
    private var bytes: Allowance

    init(_ line: any RemoteLine, clock: LinkClock) {
        self.line = line
        self.clock = clock
        frames = Allowance(Self.framesInAMinute, from: clock.now())
        bytes = Allowance(Self.bytesInAMinute, from: clock.now())
    }

    /// Passes over what the server says before the helper does. The number of the helper, `nil` when none begins.
    mutating func findHelper() async -> Int? {
        var start = HelperStart()
        while !start.isTooLong, let piece = await line.read() {
            guard let found = start.take(piece) else { continue }
            parser.append(found.rest)
            return found.number
        }
        return nil
    }

    /// `nil` when nothing more will come that could be understood. Then the line is of no more use. `heard` is called with each piece that comes.
    mutating func next(_ heard: () -> Void = {}) async -> RemoteFrame? {
        while true {
            do {
                if let frame = try parser.next() { return frames.take(at: clock.now()) ? frame : nil }
            } catch {
                return nil
            }
            guard let piece = await line.read(), bytes.take(piece.count, at: clock.now()) else { return nil }
            heard()
            parser.append(piece)
        }
    }
}
