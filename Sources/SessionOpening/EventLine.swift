import CoreServices
import Foundation

enum EventFailure: Error, Equatable {
    /// The time for the whole search is over, or the app did not answer in it.
    case late
    /// The app has answered that it cannot.
    case refusedByApp(Int)
    /// The event did not get there: the app is gone, or macOS does not let us.
    case undelivered(Int)

    var number: Int {
        switch self {
        case .late: errAETimeout
        case .refusedByApp(let number), .undelivered(let number): number
        }
    }
}

/// One conversation with one running app. All of it together has an end, whatever the app does.
struct EventLine {
    let events: any AppleEvents
    let processID: Int32
    let end: ContinuousClock.Instant

    func get(_ object: ScriptObject) throws(EventFailure) -> NSAppleEventDescriptor {
        try tell(object, AEEventClass(kAECoreSuite), AEEventID(kAEGetData)) ?? .null()
    }

    func set(_ property: ScriptObject, _ value: Bool) throws(EventFailure) {
        try tell(property, AEEventClass(kAECoreSuite), AEEventID(kAESetData), [AEKeyword(keyAEData): NSAppleEventDescriptor(boolean: value)])
    }

    @discardableResult
    func tell(_ object: ScriptObject, _ suite: AEEventClass, _ command: AEEventID, _ more: [AEKeyword: NSAppleEventDescriptor] = [:]) throws(EventFailure) -> NSAppleEventDescriptor? {
        let left = ContinuousClock.now.duration(to: end) / .seconds(1)
        guard left > 0 else { throw .late }
        let event = NSAppleEventDescriptor(
            eventClass: suite, eventID: command, targetDescriptor: NSAppleEventDescriptor(processIdentifier: processID),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(object.descriptor, forKeyword: AEKeyword(keyDirectObject))
        for (name, value) in more { event.setParam(value, forKeyword: name) }
        let answer: NSAppleEventDescriptor
        do { answer = try events.send(event, within: left) } catch {
            let number = (error as NSError).code
            throw number == errAETimeout ? .late : .undelivered(number)
        }
        if let number = answer.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value, number != noErr { throw .refusedByApp(Int(number)) }
        return answer.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))
    }
}

extension NSAppleEventDescriptor {
    /// What is in a list and in the lists in it, in their order. "Every session of every tab" is answered with a list for each tab.
    var leaves: [NSAppleEventDescriptor] {
        guard descriptorType == typeAEList else { return [self] }
        return (0..<numberOfItems).compactMap { atIndex($0 + 1) }.flatMap(\.leaves)
    }
}

extension String {
    /// A code of four letters as events have it.
    var code: UInt32 { utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
