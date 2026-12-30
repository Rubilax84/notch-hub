import Foundation
import LoadCore

/// One figure in words: its name and what is written beside or under it.
struct Line: Equatable, Identifiable {
    var title: String
    var text: String
    var id: String { title }

    /// Stands where a figure will be in a moment.
    static let awaited = "–"
}

/// A figure that has a full measure, as a ring shows it.
struct Dial: Equatable, Identifiable {
    enum Kind: Hashable {
        case processor, heat, memory, power
        case graphics, fan
        /// One kind of core, by its place among them: the fastest come first.
        case cores(Int)
    }

    var kind: Kind
    var line: Line
    /// `nil` while it is awaited.
    var share: Double?
    /// What belongs to it and has no ring of its own.
    var detail: String?
    /// Beyond what is usual, the ring glows.
    var level = LoadLevel.usual
    var id: Kind { kind }

    /// For VoiceOver, after its title.
    var spoken: String { line.text == Line.awaited ? "" : [line.text, detail, level.spoken].compactMap { $0 }.joined(separator: ", ") }
}

/// The first to blame, at the foot of the tile.
struct Culprit: Equatable {
    let name: String
    let project: String?
    let figure: String

    var spoken: String { [name, project, figure].compactMap { $0 }.joined(separator: ", ") }
}

extension LoadSample {
    /// About what a chip draws for each of its cores when all of it works. There is no figure for the most it can: this one was
    /// measured on an M5 with ten cores, and beyond it the ring is full.
    private static let wattsForEachCore = 2.5
    private static let usualCores = 10
    /// About what the display and the rest take. Only for the length of the ring.
    private static let wattsBesideTheChip = 10.0

    /// The four of the page, and the first two of them on the tile. One that this Mac does not tell is left out.
    func dials(locale: Locale = .current) -> [Dial] {
        let words = Words(locale: locale), count = cores.reduce(0) { $0 + $1.count }
        let most = Double(count > 0 ? count : Self.usualCores) * Self.wattsForEachCore
        func dial<Value>(_ kind: Dial.Kind, _ title: String, _ figure: Figure<Value>, _ text: (Value) -> String?, _ share: (Value) -> Double?, level: (Value) -> LoadLevel = { _ in .usual }) -> Dial? {
            line(title, figure, text).map { Dial(kind: kind, line: $0, share: figure.value.flatMap(share), level: figure.value.map(level) ?? .usual) }
        }
        return [
            dial(.processor, "Processor", processor, words.percent, { $0 }, level: LoadLevel.init(use:)),
            dial(.heat, temperature.value?.place == .hottestSensor ? "Hottest sensor" : "Heat", temperature, { words.degrees($0.celsius) }, { $0.celsius / 100 }, level: { LoadLevel($0) }),
            dial(.memory, "Memory", memory, { words.gigabytes($0.used, digits: 0) }, { $0.total > 0 ? Double($0.used) / Double($0.total) : nil }, level: { LoadLevel($0.pressure) }),
            // Many watts are nothing bad, so this ring never glows. What the whole Mac draws comes from the controller and never stands still, as the counters of the chip sometimes do.
            macPower == .missing
                ? dial(.power, "Chip power", power, words.watts(\.total)) { $0.total.map { $0 / most } }
                : dial(.power, "Power", macPower, words.watts) { $0 / (most + Self.wattsBesideTheChip) },
        ].compactMap { $0 }
    }

    /// The second row of the page: what stands behind the first.
    func innerDials(locale: Locale = .current) -> [Dial] {
        let words = Words(locale: locale)
        let cores = cores.enumerated().compactMap { place, kind in
            line("\(kind.name) cores", kind.use, words.percent).map {
                Dial(kind: .cores(place), line: $0, share: kind.use.value, detail: kind.frequency.value.map(words.gigahertz))
            }
        }
        let graphics = line("Graphics", graphics, words.percent).map {
            Dial(kind: .graphics, line: $0, share: self.graphics.value, detail: power.value?.graphics.map(words.watts))
        }
        let fan = line(fans.value.map { $0.count > 1 } == true ? "Fans" : "Fan", fans, words.turns).map {
            Dial(kind: .fan, line: $0, share: fans.value.flatMap(Self.share), detail: fans.value?.contains { $0.turns >= 1 } == true ? "rpm" : nil)
        }
        return cores + [graphics, fan].compactMap { $0 }
    }

    /// Of the most they can. The faster one is the one that is heard.
    private static func share(of fans: [Fan]) -> Double? { fans.compactMap { fan in fan.most.map { fan.turns / $0 } }.max() }

    /// What stands in place of the figures when this Mac tells none at all.
    var silence: String? { dials().isEmpty && innerDials().isEmpty && jobs == .missing ? "It tells no figures" : nil }

    /// The tile in words, for VoiceOver.
    func spoken(strain: Strain?, isAwake: Bool = false, locale: Locale = .current) -> String {
        let figures = dials(locale: locale).filter { $0.line.text != Line.awaited }.map { "\($0.line.title) \($0.line.text)" }
        return ([strain?.title ?? "Mac"] + figures + [culprit(of: strain, locale: locale)?.spoken, silence, isAwake ? "Kept awake" : nil].compactMap { $0 }).joined(separator: ", ")
    }

    /// Who has the memory when that is short, else who keeps the processor busy. Nobody is blamed for the wrong thing.
    func culprit(of strain: Strain?, locale: Locale = .current) -> Culprit? {
        guard strain?.isOfMemory == true else { return jobs.value?.first.map { Culprit(name: $0.name, project: $0.project, figure: $0.coresText(locale: locale)) } }
        return memoryHolder.value.map { Culprit(name: $0.name, project: $0.project, figure: $0.text(locale: locale)) }
    }

    private func line<Value>(_ title: String, _ figure: Figure<Value>, _ words: (Value) -> String?) -> Line? {
        figure.text(words).map { Line(title: title, text: $0) }
    }
}

extension MemoryHolder {
    /// Below 10 the first decimal still says something.
    func text(locale: Locale = .current) -> String { Words(locale: locale).gigabytes(bytes, digits: bytes < UInt64(9.95 * 0x1p30) ? 1 : 0) }
}

extension Strain {
    /// The card of the page in words, for VoiceOver.
    func spoken(holder: MemoryHolder?, locale: Locale = .current) -> String {
        guard isOfMemory, let holder else { return "\(title), \(meaning)" }
        return [title, "Most is used by \(holder.name)", holder.project, holder.text(locale: locale)].compactMap { $0 }.joined(separator: ", ")
    }
}

extension LastMinute {
    /// The most there was, `nil` when nobody has looked yet.
    func peak(locale: Locale = .current) -> String? { lines.joined().filter { $0.place >= 0 }.map(\.use).max().map(Words(locale: locale).percent) }
}

extension Job {
    /// In cores: 1 is one in full use.
    func coresText(locale: Locale = .current, withUnit: Bool = true) -> String {
        share.formatted(.number.precision(.fractionLength(1)).locale(locale)) + (withUnit ? " cores" : "")
    }

    /// For VoiceOver.
    func spoken(locale: Locale = .current) -> String { [name, project, coresText(locale: locale)].compactMap { $0 }.joined(separator: ", ") }
}

private extension Figure {
    /// `nil` when there is nothing to show.
    func text(_ words: (Value) -> String?) -> String? {
        switch self {
        case .missing: nil
        case .pending: Line.awaited
        case .known(let value): words(value)
        }
    }
}

/// Numbers with their units, as the user's region writes them.
private struct Words {
    let locale: Locale

    func percent(_ share: Double) -> String { share.formatted(.percent.precision(.fractionLength(0)).locale(locale)) }

    /// Below 10 the first decimal still says something.
    func watts(_ watts: Double) -> String { measured(watts, UnitPower.watts, digits: watts < 9.95 ? 1 : 0) }

    func watts(_ part: KeyPath<ChipPower, Double?>) -> (ChipPower) -> String? { { $0[keyPath: part].map(watts) } }

    /// Without the letter of the scale: it is the one the user knows.
    func degrees(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .narrow, usage: .general, hidesScaleName: true, numberFormatStyle: .number.precision(.fractionLength(0))).locale(locale))
    }

    func gigahertz(_ hertz: Double) -> String { measured(hertz / 1e9, UnitFrequency.gigahertz, digits: 1) }

    /// As macOS counts memory: a Mac with 32 GB has 32 × 1024³ bytes.
    func gigabytes(_ bytes: UInt64, digits: Int) -> String { measured(Double(bytes) / 0x1p30, UnitInformationStorage.gigabytes, digits: digits) }

    /// Of the fastest: two fans of a Mac turn nearly alike.
    func turns(_ fans: [Fan]) -> String {
        let most = fans.map(\.turns).max() ?? 0
        return most < 1 ? "Off" : most.formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    private func measured<Unit: Dimension>(_ value: Double, _ unit: Unit, digits: Int) -> String {
        Measurement(value: value, unit: unit)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(digits))).locale(locale))
    }
}
