import CoreServices
import Foundation
@testable import SessionOpening

/// An app that answers events. What it says to one is for each app its own.
class FakeApp: AppleEvents, @unchecked Sendable { // each search uses it from one thread
    /// What was told, and not only asked.
    var told: [String] = []
    private(set) var asked = 0
    private(set) var times: [Double] = [], processes: Set<Int32> = []
    /// The error of macOS in place of an answer, by the number of the event.
    var undelivered: (Int) -> Int? = { _ in nil }
    /// The error of the app for a place.
    var refused: (String) -> Int32? = { _ in nil }

    func consent(of processID: Int32, asks: Bool) -> Consent { asks ? .given : .undecided }

    func send(_ event: NSAppleEventDescriptor, within seconds: Double) throws -> NSAppleEventDescriptor {
        defer { asked += 1 }
        times.append(seconds)
        let process = event.attributeDescriptor(forKeyword: AEKeyword(keyAddressAttr))!.coerce(toDescriptorType: typeKernelProcessID)!
        processes.insert(process.data.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        if let number = undelivered(asked) { throw NSError(domain: NSOSStatusErrorDomain, code: number) }
        let answer = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEAnswer), targetDescriptor: nil, returnID: 0, transactionID: 0)
        switch self.answer(to: event) {
        case .success(let value): value.map { answer.setParam($0, forKeyword: AEKeyword(keyDirectObject)) }
        case .failure(let error): answer.setParam(NSAppleEventDescriptor(int32: error.number), forKeyword: AEKeyword(keyErrorNumber))
        }
        return answer
    }

    struct Refusal: Error { let number: Int32 }

    func answer(to event: NSAppleEventDescriptor) -> Result<NSAppleEventDescriptor?, Refusal> { .success(nil) }

    func name(_ object: NSAppleEventDescriptor) -> String { object.part(keyAEKeyData).stringValue! }

    func named(_ kind: String, _ form: String, _ data: NSAppleEventDescriptor, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let parts = NSAppleEventDescriptor.record()
        parts.setDescriptor(NSAppleEventDescriptor(typeCode: kind.code), forKeyword: AEKeyword(keyAEDesiredClass))
        parts.setDescriptor(NSAppleEventDescriptor(enumCode: form.code), forKeyword: AEKeyword(keyAEKeyForm))
        parts.setDescriptor(data, forKeyword: AEKeyword(keyAEKeyData))
        parts.setDescriptor(owner, forKeyword: AEKeyword(keyAEContainer))
        return parts.coerce(toDescriptorType: typeObjectSpecifier)!
    }
}

extension NSAppleEventDescriptor {
    func part(_ name: Int) -> NSAppleEventDescriptor { forKeyword(AEKeyword(name)) ?? .null() }

    static func every(_ items: [NSAppleEventDescriptor]) -> NSAppleEventDescriptor {
        let list = NSAppleEventDescriptor.list()
        items.forEach { list.insert($0, at: 0) }
        return list
    }
}
