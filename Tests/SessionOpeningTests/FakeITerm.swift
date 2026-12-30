import CoreServices
import Foundation
@testable import SessionOpening

/// Answers events as iTerm does by its dictionary. How Cocoa words such an answer was seen with a scriptable app of these codes
/// (docs/open-session.md): a list for each window, with a list for each tab in it, and in that each session with its tab and window.
final class FakeITerm: FakeApp, @unchecked Sendable {
    struct Window {
        let id: Int32
        /// The panes of each tab: the id and the terminal.
        var tabs: [[(id: String, terminal: String?)]]
        var isMinimised = false
    }

    var windows: [Window]
    /// Whether it names a session without its tab, which the real one was not seen to do.
    var isBare = false

    init(_ windows: [Window]) { self.windows = windows }

    override func answer(to event: NSAppleEventDescriptor) -> Result<NSAppleEventDescriptor?, Refusal> {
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

    private func session(_ id: String, _ tab: Int, _ window: Window) -> NSAppleEventDescriptor {
        let window = named("cwin", "ID  ", NSAppleEventDescriptor(int32: window.id), of: .null()), tab = named("Trmt", "indx", NSAppleEventDescriptor(int32: Int32(tab + 1)), of: window)
        return named("Trms", "ID  ", NSAppleEventDescriptor(string: id), of: isBare ? .null() : tab)
    }

}
