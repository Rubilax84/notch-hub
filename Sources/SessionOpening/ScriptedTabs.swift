/// What one terminal calls its tabs, from its own dictionary. It is asked which terminal each of them has, and told to show one: never what is in it,
/// how it is called or what runs there, and nothing is ever typed.
protocol TerminalScript: Sendable {
    var app: String { get }
    var name: String { get }
    /// All that have a terminal, in all windows. A split is one of its own.
    var places: ScriptObject { get }
    /// The property with the terminal, as `/dev/ttys003`.
    var terminal: ScriptObject.Code { get }
    /// `false` when the place was not told of as it has to be, and then nothing was changed.
    func show(_ place: ScriptObject, _ line: EventLine) throws(EventFailure) -> Bool
}

/// The tabs of a terminal that can be told by events to show one.
public struct ScriptedTabs: TerminalTabs {
    private let script: any TerminalScript
    private let events: any AppleEvents

    init(_ script: any TerminalScript, _ events: any AppleEvents = MacAppleEvents()) { (self.script, self.events) = (script, events) }

    public static let iTerm = ScriptedTabs(ITermScript())
    public static let terminal = ScriptedTabs(TerminalAppScript())
    public static let ghostty = ScriptedTabs(GhosttyScript())

    public var app: String { script.app }
    public var name: String { script.name }

    public func consent(of processID: Int32, asks: Bool) -> Consent { events.consent(of: processID, asks: asks) }

    public func choose(_ terminal: String, in processID: Int32, until end: ContinuousClock.Instant) -> TabSearch {
        let line = EventLine(events: events, processID: processID, end: end)
        do throws(EventFailure) {
            var found: [ScriptObject] = []
            for place in try line.get(script.places).leaves.compactMap(ScriptObject.init) where try path(of: place, line) == terminal { found.append(place) }
            guard let place = found.first else { return .notThere }
            guard found.count == 1 else { return .ambiguous }
            return try script.show(place, line) ? .chosen : .notThere
        } catch {
            return error == .late ? .late : .failed(error.number)
        }
    }

    /// `nil` for one that has ended since, or has no terminal, and everywhere in a version that does not know this property yet.
    private func path(of place: ScriptObject, _ line: EventLine) throws(EventFailure) -> String? {
        do throws(EventFailure) { return try line.get(place.property(script.terminal)).stringValue } catch {
            guard case .refusedByApp = error else { throw error }
            return nil
        }
    }
}
