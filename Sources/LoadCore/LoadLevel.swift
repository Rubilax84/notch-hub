/// How far a figure of the Mac is beyond what is usual. What is usual differs from figure to figure: 90 degrees are an everyday matter for a
/// chip at work, and memory is nearly full on any Mac that is used.
public enum LoadLevel: Int, Comparable, CaseIterable, Sendable {
    case usual, raised, high, extreme

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Of all cores, 0 to 1. Rounded as it is shown, so that 70% never stands there without its colour.
    public init(use: Double) { self.init((use * 100).rounded(), raised: 70, high: 85, extreme: 95) }

    /// From 60 to 102 degrees were seen on a Mac that was well. Once macOS slows it down, no figure makes that better.
    public init(_ temperature: Temperature) {
        self = temperature.slowsDown ? .extreme : Self(temperature.celsius.rounded(), raised: 90, high: 97, extreme: 103)
    }

    /// How much is in use says little, so macOS is asked how it copes.
    public init(_ pressure: MemoryPressure) {
        self = switch pressure {
        case .normal: .usual
        case .short: .raised
        case .critical: .extreme
        }
    }

    private init(_ value: Double, raised: Double, high: Double, extreme: Double) {
        self = value >= extreme ? .extreme : value >= high ? .high : value >= raised ? .raised : .usual
    }
}

/// How macOS copes with the memory it has.
public enum MemoryPressure: Comparable, Sendable {
    case normal
    /// It has to press and move things to go on.
    case short
    /// It begins to end programs.
    case critical
}
