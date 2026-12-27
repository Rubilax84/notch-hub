import Foundation
import IOKit

/// The controller that watches over heat, fans and power. Its keys have four letters. The way to ask it is not documented.
final class SMC {
    private let connection: io_connect_t
    /// What the first question about a key told: only the second one is asked again.
    private var kinds: [String: Kind?] = [:]

    private struct Kind {
        var size: UInt32
        var type: String
    }

    init?(service: String = "AppleSMC") {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(service))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        self.connection = connection
    }

    deinit { IOServiceClose(connection) }

    /// `nil` when there is no such key, or its value is of a kind we do not read.
    func number(_ key: String) -> Double? {
        if kinds[key] == nil { kinds[key] = .some(kind(of: key)) }
        guard let kind = kinds[key] ?? nil else { return nil }
        var question = Message(command: 5, key: key)
        question.size = kind.size
        guard let answer = ask(question) else { return nil }
        return Self.number(answer.value, type: kind.type)
    }

    /// Every key there is, in about 6 ms.
    func keys() -> [String] {
        var question = Message(command: 5, key: "#KEY")
        question.size = 4
        guard let answer = ask(question) else { return [] }
        let count = answer.value.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return (0..<min(count, 10_000)).compactMap { index in
            var question = Message(command: 8)
            question.index = index
            return ask(question)?.key
        }
    }

    static func number(_ value: [UInt8], type: String) -> Double? {
        switch type {
        case "flt ":
            guard value.count >= 4 else { return nil }
            let number = Float(bitPattern: value.prefix(4).reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
            return number.isFinite ? Double(number) : nil
        case "ui8 ": return value.first.map(Double.init)
        default: return nil
        }
    }

    private func kind(of key: String) -> Kind? {
        ask(Message(command: 9, key: key)).map { Kind(size: $0.size, type: $0.type) }
    }

    private func ask(_ question: Message) -> Message? {
        var answer = [UInt8](repeating: 0, count: Message.length), size = Message.length
        let result = IOConnectCallStructMethod(connection, 2, question.bytes, Message.length, &answer, &size)
        guard result == KERN_SUCCESS, size == Message.length else { return nil }
        let message = Message(bytes: answer)
        return message.isRefused ? nil : message
    }
}

/// What is sent to the controller and comes back, field by field.
private struct Message {
    static let length = 80
    private(set) var bytes: [UInt8]

    init(bytes: [UInt8]) { self.bytes = bytes }

    init(command: UInt8, key: String? = nil) {
        bytes = [UInt8](repeating: 0, count: Self.length)
        bytes[42] = command
        if let key { self[0] = key.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    }

    private subscript(offset: Int) -> UInt32 {
        get { bytes[offset..<offset + 4].reversed().reduce(0) { $0 << 8 | UInt32($1) } }
        set { for index in 0..<4 { bytes[offset + index] = UInt8(truncatingIfNeeded: newValue >> (8 * index)) } }
    }

    private func text(at offset: Int) -> String { String(decoding: bytes[offset..<offset + 4].reversed(), as: UTF8.self) }

    var key: String { text(at: 0) }
    var size: UInt32 { get { self[28] } set { self[28] = newValue } }
    var type: String { text(at: 32) }
    var isRefused: Bool { bytes[40] != 0 }
    var index: UInt32 { get { self[44] } set { self[44] = newValue } }
    var value: [UInt8] { Array(bytes[48...]) }
}
