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
    enum Kind { case processor, heat, memory, power }

    var kind: Kind
    var line: Line
    /// `nil` while it is awaited.
    var share: Double?
    var id: Kind { kind }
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
        func dial<Value>(_ kind: Dial.Kind, _ title: String, _ figure: Figure<Value>, _ text: (Value) -> String?, _ share: (Value) -> Double?) -> Dial? {
            line(title, figure, text).map { Dial(kind: kind, line: $0, share: figure.value.flatMap(share)) }
        }
        return [
            dial(.processor, "Processor", processor, words.percent) { $0 },
            dial(.heat, temperature.value?.place == .hottestSensor ? "Hottest sensor" : "Heat", temperature, { words.degrees($0.celsius) }) { $0.celsius / 100 },
            dial(.memory, "Memory", memory, { words.gigabytes($0.used, digits: 0) }) { $0.total > 0 ? Double($0.used) / Double($0.total) : nil },
            // What the whole Mac draws comes from the controller and never stands still, as the counters of the chip sometimes do.
            macPower == .missing
                ? dial(.power, "Chip power", power, words.watts(\.total)) { $0.total.map { $0 / most } }
                : dial(.power, "Power", macPower, words.watts) { $0 / (most + Self.wattsBesideTheChip) },
        ].compactMap { $0 }
    }

    /// What the rings have no room for.
    func details(locale: Locale = .current) -> [Line] {
        let words = Words(locale: locale)
        let cores = cores.map { kind in
            Line(title: "\(kind.name) cores", text: Self.joined(kind.use.text(words.percent), kind.frequency.text(words.gigahertz)) ?? Line.awaited)
        }
        let parts: [Line?] = [
            line("Processor", power, words.watts(\.processor)),
            Self.joined(graphics.text(words.percent), line("", power, words.watts(\.graphics))?.text).map { Line(title: "Graphics", text: $0) },
            line("Neural engine", power, words.watts(\.neuralEngine)),
            line("Memory", memory) { "\(words.number($0.used, digits: 1)) of \(words.gigabytes($0.total, digits: 0))" },
            line(fans.value.map { $0.count > 1 } == true ? "Fans" : "Fan", fans, words.turns),
        ]
        return cores + parts.compactMap { $0 }
    }

    /// The tile in words, for VoiceOver.
    func spoken(strain: Strain?, locale: Locale = .current) -> String {
        let figures = dials(locale: locale).filter { $0.line.text != Line.awaited }.map { "\($0.line.title) \($0.line.text)" }
        return ([strain?.title ?? "Mac"] + figures + [jobs.value?.first?.spoken(locale: locale)].compactMap { $0 }).joined(separator: ", ")
    }

    private func line<Value>(_ title: String, _ figure: Figure<Value>, _ words: (Value) -> String?) -> Line? {
        figure.text(words).map { Line(title: title, text: $0) }
    }

    /// Two figures of one thing. One that is awaited is not worth a dash beside the other.
    private static func joined(_ first: String?, _ second: String?) -> String? {
        let parts = [first, second].compactMap { $0 }, known = parts.filter { $0 != Line.awaited }
        return parts.isEmpty ? nil : known.isEmpty ? Line.awaited : known.joined(separator: ", ")
    }
}

extension LastMinute {
    /// The most there was, `nil` when nobody has looked yet.
    func peak(locale: Locale = .current) -> String? { lines.joined().map(\.use).max().map(Words(locale: locale).percent) }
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

    func number(_ bytes: UInt64, digits: Int) -> String { (Double(bytes) / 0x1p30).formatted(.number.precision(.fractionLength(digits)).locale(locale)) }

    func turns(_ fans: [Double]) -> String {
        guard fans.contains(where: { $0 >= 1 }) else { return "Off" }
        return fans.map { $0.formatted(.number.precision(.fractionLength(0)).locale(locale)) }.joined(separator: " and ") + " rpm"
    }

    private func measured<Unit: Dimension>(_ value: Double, _ unit: Unit, digits: Int) -> String {
        Measurement(value: value, unit: unit)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(digits))).locale(locale))
    }
}
