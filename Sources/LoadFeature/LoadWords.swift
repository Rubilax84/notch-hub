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

extension LoadSample {
    /// The four of the row. One that this Mac does not tell is left out.
    func headlines(locale: Locale = .current) -> [Line] {
        let words = Words(locale: locale)
        return [
            line("Power", power, words.watts(\.total)),
            line("Processor", processor, words.percent),
            line(temperature.value?.place == .hottestSensor ? "Hottest sensor" : "Temperature", temperature) { words.degrees($0.celsius) },
            line("Memory", memory) { words.gigabytes($0.used, digits: 0) },
        ].compactMap { $0 }
    }

    /// What the row has no room for.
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
            line("Whole Mac", macPower, words.watts),
            line(fans.value.map { $0.count > 1 } == true ? "Fans" : "Fan", fans, words.turns),
        ]
        return cores + parts.compactMap { $0 }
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

extension Job {
    /// Counted as Activity Monitor does: 100% is one core.
    func shareText(locale: Locale = .current) -> String { Words(locale: locale).percent(share) }

    /// For VoiceOver.
    func spoken(locale: Locale = .current) -> String {
        [name, project, "\(shareText(locale: locale)) of a core"].compactMap { $0 }.joined(separator: ", ")
    }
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

    func degrees(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .general, numberFormatStyle: .number.precision(.fractionLength(0))).locale(locale))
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
