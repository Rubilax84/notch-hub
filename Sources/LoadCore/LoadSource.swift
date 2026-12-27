/// What the Mac does, sampled for as long as somebody listens and not a moment longer.
public protocol LoadSource: Sendable {
    /// The first comes at once, a second one soon after it, and then one each second.
    func samples() -> AsyncStream<LoadSample>
}

/// Signs that the Mac has too much to do, for a hub that is closed.
/// It costs next to nothing: the system's own notices are awaited, and nothing is measured while nothing suggests work.
public protocol StrainSource: Sendable {
    func signs() -> AsyncStream<StrainSigns>
}
