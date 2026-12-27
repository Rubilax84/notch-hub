/// What the Mac does, sampled for as long as somebody listens and not a moment longer.
public protocol LoadSource: Sendable {
    /// The first comes at once, a second one soon after it, and then one every two seconds.
    func samples() -> AsyncStream<LoadSample>
}

/// Signs that the Mac has too much to do, for a hub that is closed.
/// It costs next to nothing: the system's own notices are awaited, and nothing is measured while nothing suggests work.
public protocol StrainSource: Sendable {
    func signs() -> AsyncStream<StrainSigns>
}

/// How busy the processor is, 0 to 1, and nothing else: so little that it can be asked all the time.
public protocol UseSource: Sendable {
    func uses() -> AsyncStream<Double>
}
