import CoreServices
import Foundation
@testable import SessionOpening

/// Answers events as iTerm does by its dictionary. How Cocoa words such an answer was seen with a scriptable app of these codes
/// (docs/open-session.md): a list for each window, with a list for each tab in it, and in that each session with its tab and window.
final class FakeITerm: AppleEvents, @unchecked Sendable { // each search uses it from one thread
    struct Window {
        let id: Int32
        /// The panes of each tab: the id and the terminal.
        var tabs: [[(id: String, terminal: String?)]]
        var isMinimised = false
    }

    var windows: [Window]
    /// What was told, and not only asked.
    private(set) var told: [String] = []
    private(set) var asked = 0
    private(set) var times: [Double] = [], processes: Set<Int32> = []
    /// The error of macOS in place of an answer, by the number of the event.
    var undelivered: (Int) -> Int? = { _ in nil }
    /// The error of iTerm for a session.
    var refused: (String) -> Int32? = { _ in nil }
    /// Whether it names a session without its tab, which the real one was not seen to do.
    var isBare = false

    init(_ windows: [Window]) { self.windows = windows }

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

    private struct Refusal: Error { let number: Int32 }

    private func answer(to event: NSAppleEventDescriptor) -> Result<NSAppleEventDescriptor?, Refusal> {
        let object = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))!, form = object.part(keyAEKeyForm).enumCodeValue
        switch (event.eventClass, event.eventID) {
        case ("core".code, "getd".code) where form == "indx".code:
            return .success(isEverySession(object) ? .every(windows.map { window in .every(window.tabs.indices.map { tab in .every(window.tabs[tab].map { session($0.id, tab, window) }) }) }) : nil)
        case ("core".code, "getd".code):
            let owner = object.part(keyAEContainer)
            switch object.part(keyAEKeyData).typeCodeValue {
            case "Stty".code:
                let id = owner.part(keyAEKeyData).stringValue!
                if let number = refused(id) { return .failure(Refusal(number: number)) }
                let terminal = windows.flatMap(\.tabs).joined().first { $0.id == id }!.terminal
                return .success(terminal.map { NSAppleEventDescriptor(string: $0) } ?? NSAppleEventDescriptor(typeCode: "msng".code))
            case "pmnd".code: return .success(NSAppleEventDescriptor(boolean: windows.first { $0.id == owner.part(keyAEKeyData).int32Value }!.isMinimised))
            default: told.append("asked for something else")
            }
        case ("core".code, "setd".code): told.append("window \(name(object.part(keyAEContainer))) minimised \(event.paramDescriptor(forKeyword: "data".code)!.booleanValue)")
        case ("Itrm".code, "slct".code): told.append("\(object.part(keyAEDesiredClass).typeCodeValue == "cwin".code ? "window" : object.part(keyAEDesiredClass).typeCodeValue == "Trmt".code ? "tab" : "session") \(name(object))")
        default: told.append("told something else")
        }
        return .success(nil)
    }

    private func isEverySession(_ object: NSAppleEventDescriptor) -> Bool {
        let tabs = object.part(keyAEContainer), windows = tabs.part(keyAEContainer)
        return [object, tabs, windows].map { $0.part(keyAEDesiredClass).typeCodeValue } == ["Trms".code, "Trmt".code, "cwin".code]
            && [object, tabs, windows].allSatisfy { $0.part(keyAEKeyData).data == withUnsafeBytes(of: "all ".code) { Data($0) } }
    }

    private func name(_ object: NSAppleEventDescriptor) -> String { object.part(keyAEKeyData).stringValue! }

    private func session(_ id: String, _ tab: Int, _ window: Window) -> NSAppleEventDescriptor {
        let window = named("cwin", "ID  ", NSAppleEventDescriptor(int32: window.id), of: .null()), tab = named("Trmt", "indx", NSAppleEventDescriptor(int32: Int32(tab + 1)), of: window)
        return named("Trms", "ID  ", NSAppleEventDescriptor(string: id), of: isBare ? .null() : tab)
    }

    private func named(_ kind: String, _ form: String, _ data: NSAppleEventDescriptor, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let parts = NSAppleEventDescriptor.record()
        parts.setDescriptor(NSAppleEventDescriptor(typeCode: kind.code), forKeyword: AEKeyword(keyAEDesiredClass))
        parts.setDescriptor(NSAppleEventDescriptor(enumCode: form.code), forKeyword: AEKeyword(keyAEKeyForm))
        parts.setDescriptor(data, forKeyword: AEKeyword(keyAEKeyData))
        parts.setDescriptor(owner, forKeyword: AEKeyword(keyAEContainer))
        return parts.coerce(toDescriptorType: typeObjectSpecifier)!
    }
}

private extension NSAppleEventDescriptor {
    func part(_ name: Int) -> NSAppleEventDescriptor { forKeyword(AEKeyword(name)) ?? .null() }

    static func every(_ items: [NSAppleEventDescriptor]) -> NSAppleEventDescriptor {
        let list = NSAppleEventDescriptor.list()
        items.forEach { list.insert($0, at: 0) }
        return list
    }
}
