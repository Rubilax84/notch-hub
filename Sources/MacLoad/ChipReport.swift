import Foundation

/// The counters of the chip at one moment.
struct ChipReport {
    /// Energy used since the Mac was started.
    struct Energy {
        var name: String
        var unit: String
        var value: Int64
        /// When the chip wrote it down, by `awakeTime()`. Unread counters stand still, so the first one may be hours old.
        var time: Double
    }

    /// How long something has been in each of its states since the Mac was started.
    struct States {
        var name: String
        var ticks: [(state: String, ticks: Int64)]
    }

    var energies: [Energy] = []
    var states: [States] = []
}

/// Reads them through `libIOReport`, a private library, as `powermetrics` does.
final class ChipReporter {
    static let library = "/usr/lib/libIOReport.dylib"

    private let functions: Functions
    private let subscription: CFTypeRef
    private let channels: CFMutableDictionary
    /// They stay the same, and to ask for them takes longer than for the figures.
    private var stateNames: [String: [String]] = [:]

    convenience init?(library: String = ChipReporter.library, isWanted: (String) -> Bool) {
        guard let channels = Channels(library: library, isWanted: isWanted) else { return nil }
        self.init(channels)
    }

    /// `nil` also when fewer answer than did at first, as when a driver was started anew: then they have to be found again.
    init?(_ wanted: Channels) {
        guard let (subscription, channels) = wanted.subscribe(), wanted.answers(subscription, channels) == wanted.answering else { return nil }
        functions = wanted.functions
        self.subscription = subscription
        self.channels = channels
    }

    func read() -> ChipReport? {
        guard let sample = functions.sample(subscription, channels, nil)?.takeRetainedValue() as NSDictionary?,
              let channels = sample[Channels.key] as? [NSDictionary] else { return nil }
        var report = ChipReport()
        for channel in channels {
            guard let name = functions.name(channel)?.takeUnretainedValue() as String? else { continue }
            let count = functions.stateCount(channel)
            if count > 0 {
                let names = stateNames[name] ?? (0..<count).map { functions.stateName(channel, $0)?.takeUnretainedValue() as String? ?? "" }
                stateNames[name] = names
                report.states.append(.init(name: name, ticks: names.enumerated().map { ($1, functions.stateTicks(channel, Int32($0))) }))
            } else if let unit = functions.unit(channel)?.takeUnretainedValue() as String?, let time = Self.time(of: channel) {
                report.energies.append(.init(name: name, unit: unit, value: functions.value(channel, 0), time: time))
            }
        }
        return report
    }

    /// The kernel's own record behind a value: two numbers of the channel, its kind, the time, the value.
    private static func time(of channel: NSDictionary) -> Double? {
        guard let record = channel["RawElements"] as? Data, record.count >= 32 else { return nil }
        let ticks = record.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 24, as: UInt64.self) }
        let time = Double(ticks) * secondsPerTick
        // Anything else is not a time, and the record is not what we took it for.
        return time > 0 && time <= awakeTime() + 1 ? time : nil
    }

    /// What there is to ask for. To find it takes about 0.1 s of the processor, and it stays the same for as long as the Mac runs.
    struct Channels: @unchecked Sendable { // nothing in it changes after it is made
        /// The only groups that are asked for, each with the parts of it.
        private static let groups = [("Energy Model", nil), ("CPU Stats", "CPU Core Performance States"), ("GPU Stats", "GPU Performance States")]
        static let key = "IOReportChannels"

        fileprivate let functions: Functions
        var all: CFDictionary
        /// How many of them told something when they were found.
        fileprivate var answering = 0

        /// Only channels that are wanted are sampled: there are some 170 for energy alone, and each costs time.
        init?(library: String = ChipReporter.library, isWanted: (String) -> Bool) {
            guard let functions = try? Functions(library: library) else { return nil }
            let parts = Self.groups.compactMap { functions.channels($0 as CFString, $1 as CFString?, 0, 0, 0)?.takeRetainedValue() }
            guard let all = parts.first else { return nil }
            parts.dropFirst().forEach { functions.merge(all, $0, nil) }
            let wanted = Self.list(in: all).filter { functions.name($0).map { isWanted($0.takeUnretainedValue() as String) } == true }
            guard !wanted.isEmpty else { return nil }
            (all as NSMutableDictionary)[Self.key] = wanted
            self.functions = functions
            self.all = all
            guard let (subscription, channels) = subscribe() else { return nil }
            answering = answers(subscription, channels)
        }

        fileprivate func subscribe() -> (subscription: CFTypeRef, channels: CFMutableDictionary)? {
            var subscribed: Unmanaged<CFMutableDictionary>?
            guard let copy = CFDictionaryCreateMutableCopy(nil, 0, all), let subscription = functions.subscribe(nil, copy, &subscribed, 0, nil)?.takeRetainedValue(),
                  let channels = subscribed?.takeRetainedValue() else { return nil }
            return (subscription, channels)
        }

        fileprivate func answers(_ subscription: CFTypeRef, _ channels: CFMutableDictionary) -> Int {
            functions.sample(subscription, channels, nil).map { Self.list(in: $0.takeRetainedValue()).count } ?? 0
        }

        static func list(in channels: CFDictionary) -> [NSDictionary] { (channels as NSDictionary)[key] as? [NSDictionary] ?? [] }
    }

    fileprivate struct Functions {
        let channels: @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
        let merge: @convention(c) (CFMutableDictionary, CFMutableDictionary, CFTypeRef?) -> Void
        let subscribe: @convention(c) (UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> Unmanaged<CFTypeRef>?
        let sample: @convention(c) (CFTypeRef, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
        let name: @convention(c) (CFDictionary) -> Unmanaged<CFString>?
        let unit: @convention(c) (CFDictionary) -> Unmanaged<CFString>?
        let value: @convention(c) (CFDictionary, Int32) -> Int64
        let stateCount: @convention(c) (CFDictionary) -> Int32
        let stateName: @convention(c) (CFDictionary, Int32) -> Unmanaged<CFString>?
        let stateTicks: @convention(c) (CFDictionary, Int32) -> Int64

        /// All of them or none.
        init(library: String) throws {
            let library = try PrivateLibrary(library)
            channels = try library.function("IOReportCopyChannelsInGroup")
            merge = try library.function("IOReportMergeChannels")
            subscribe = try library.function("IOReportCreateSubscription")
            sample = try library.function("IOReportCreateSamples")
            name = try library.function("IOReportChannelGetChannelName")
            unit = try library.function("IOReportChannelGetUnitLabel")
            value = try library.function("IOReportSimpleGetIntegerValue")
            stateCount = try library.function("IOReportStateGetCount")
            stateName = try library.function("IOReportStateGetNameForIndex")
            stateTicks = try library.function("IOReportStateGetResidency")
        }
    }
}

/// The unit of the times the kernel writes down.
let secondsPerTick: Double = {
    var base = mach_timebase_info_data_t()
    mach_timebase_info(&base)
    return Double(base.numer) / Double(base.denom) / 1e9
}()
