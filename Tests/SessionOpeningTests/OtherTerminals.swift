import CoreServices
import Foundation
@testable import SessionOpening

/// Answers as the Terminal of macOS 27 was seen to do: a list for each window, an empty one for a window without a shell.
final class FakeTerminalApp: FakeApp, @unchecked Sendable {
    struct Window {
        let id: Int32
        /// The terminal of each tab.
        var tabs: [String]
        var isMinimised = false
    }

    private let windows: [Window]
    var isBare = false
    init(_ windows: [Window]) { self.windows = windows }

    override func answer(to event: NSAppleEventDescriptor) -> Result<NSAppleEventDescriptor?, Refusal> {
        let object = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))!, owner = object.part(keyAEContainer), key = object.part(keyAEKeyData)
        switch (event.eventClass, event.eventID) {
        case ("core".code, "getd".code) where object.isEvery("ttab") && owner.isEvery("cwin"):
            return .success(.every(windows.map { window in
                .every(window.tabs.indices.map { named("ttab", "indx", NSAppleEventDescriptor(int32: Int32($0 + 1)), of: isBare ? .null() : named("cwin", "ID  ", NSAppleEventDescriptor(int32: window.id), of: .null())) })
            }))
        case ("core".code, "getd".code) where key.typeCodeValue == "ttty".code:
            let window = windows.first { isBare || $0.id == owner.part(keyAEContainer).part(keyAEKeyData).int32Value }!
            return .success(NSAppleEventDescriptor(string: window.tabs[Int(owner.part(keyAEKeyData).int32Value) - 1]))
        case ("core".code, "getd".code) where key.typeCodeValue == "pmnd".code:
            return .success(NSAppleEventDescriptor(boolean: windows.first { $0.id == owner.part(keyAEKeyData).int32Value }!.isMinimised))
        case ("core".code, "setd".code):
            let isTab = owner.part(keyAEDesiredClass).typeCodeValue == "ttab".code
            let place = isTab ? "tab \(name(owner)) of \(name(owner.part(keyAEContainer)))" : "window \(name(owner))"
            told.append("\(place) \(NSFileTypeForHFSTypeCode(key.typeCodeValue)!.trimmingCharacters(in: ["'"])) \(event.paramDescriptor(forKeyword: "data".code)!.booleanValue)")
        default: told.append("something else")
        }
        return .success(nil)
    }
}

/// Answers as Ghostty 1.4 does by its source: all terminals in one list, each by its id and without its window.
final class FakeGhostty: FakeApp, @unchecked Sendable {
    private let terminals: [(id: String, path: String)]
    var kind = "Gtrm"
    init(_ terminals: [(id: String, path: String)]) { self.terminals = terminals }

    override func answer(to event: NSAppleEventDescriptor) -> Result<NSAppleEventDescriptor?, Refusal> {
        let object = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))!
        switch (event.eventClass, event.eventID) {
        case ("core".code, "getd".code) where object.isEvery("Gtrm"):
            return .success(.every(terminals.map { named(kind, "ID  ", NSAppleEventDescriptor(string: $0.id), of: .null()) }))
        case ("core".code, "getd".code) where object.part(keyAEKeyData).typeCodeValue == "Gtty".code:
            let id = name(object.part(keyAEContainer))
            if let number = refused(id) { return .failure(Refusal(number: number)) }
            return .success(NSAppleEventDescriptor(string: terminals.first { $0.id == id }!.path))
        case ("Ghst".code, "Fcus".code): told.append("focus \(name(object))")
        default: told.append("something else")
        }
        return .success(nil)
    }
}

private extension NSAppleEventDescriptor {
    func isEvery(_ kind: String) -> Bool {
        part(keyAEDesiredClass).typeCodeValue == kind.code && part(keyAEKeyData).data == withUnsafeBytes(of: "all ".code) { Data($0) }
    }
}
