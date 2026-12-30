import Foundation

/// Any JSON, kept as it came.
public enum JSONValue: Encodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    /// A whole number that a `Double` would round: another account, another message.
    case long(Decimal)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// Only what every reader understands alike. Of a name that stands twice in an object the system keeps the first and drops
    /// the other without a word, while JavaScript takes the last: then there are more names in the text than in the result.
    public init?(parsing data: Data) {
        guard let outline = JSONOutline(data), outline.isShallow, let parsed = try? JSONSerialization.jsonObject(with: data) else { return nil }
        self.init(parsed)
        guard nameCount == outline.names else { return nil }
    }

    /// Whether it can be read without harm, whatever it says.
    public static func isShallow(_ data: Data) -> Bool { JSONOutline(data)?.isShallow == true }

    /// In all objects together.
    private var nameCount: Int {
        switch self {
        case .null, .bool, .number, .long, .string: 0
        case .array(let values): values.reduce(0) { $0 + $1.nameCount }
        case .object(let values): values.values.reduce(values.count) { $0 + $1.nameCount }
        }
    }

    /// `JSONDecoder` would not do: of two names that Swift takes for equal, such as "\u{E9}" and "e\u{301}",
    /// it drops one without a word. Here that is a failure.
    private init?(_ parsed: Any) {
        switch parsed {
        case is NSNull: self = .null
        case let value as NSNumber: self = CFGetTypeID(value) == CFBooleanGetTypeID() ? .bool(value.boolValue) : Self.number(value)
        case let value as String: self = .string(value)
        case let values as NSArray:
            var all: [JSONValue] = []
            for value in values {
                guard let value = JSONValue(value) else { return nil }
                all.append(value)
            }
            self = .array(all)
        case let values as NSDictionary:
            var all: [String: JSONValue] = [:]
            for (name, value) in values {
                guard let name = name as? String, all[name] == nil, let value = JSONValue(value) else { return nil }
                all[name] = value
            }
            self = .object(all)
        default: return nil
        }
    }

    /// The system keeps whole numbers of up to 64 bits as they are. What is larger, or has a fraction, is a `Double` to agents as well.
    private static func number(_ value: NSNumber) -> JSONValue {
        let isExact = switch value.objCType.pointee {
        case Int8(UInt8(ascii: "q")): Int64(exactly: value.doubleValue) == value.int64Value
        case Int8(UInt8(ascii: "Q")): UInt64(exactly: value.doubleValue) == value.uint64Value
        default: true
        }
        return isExact ? .number(value.doubleValue) : .long(value.decimalValue)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .long(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public var string: String? { if case .string(let value) = self { value } else { nil } }
    public var bool: Bool? { if case .bool(let value) = self { value } else { nil } }
    public var array: [JSONValue]? { if case .array(let values) = self { values } else { nil } }
    public var object: [String: JSONValue]? { if case .object(let value) = self { value } else { nil } }

    /// The whole value, laid out for reading.
    public var written: String? { encoded([.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) }
    /// The whole value in one line, for a program.
    public var compact: String? { encoded([.sortedKeys, .withoutEscapingSlashes]) }

    private func encoded(_ formatting: JSONEncoder.OutputFormatting) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = formatting
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) }
    }
}
