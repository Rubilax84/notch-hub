import Foundation

/// Any JSON, kept as it came.
enum JSONValue: Encodable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// Only what every reader understands alike. Of a name that stands twice in an object the system keeps the first and drops
    /// the other without a word, while JavaScript takes the last: then there are more names in the text than in the result.
    init?(parsing data: Data) {
        guard let names = NameCount(in: data)?.value, let parsed = try? JSONSerialization.jsonObject(with: data) else { return nil }
        self.init(parsed)
        guard nameCount == names else { return nil }
    }

    /// In all objects together.
    private var nameCount: Int {
        switch self {
        case .null, .bool, .number, .string: 0
        case .array(let values): values.reduce(0) { $0 + $1.nameCount }
        case .object(let values): values.values.reduce(values.count) { $0 + $1.nameCount }
        }
    }

    /// `JSONDecoder` would not do: of two names that Swift takes for equal, such as "\u{E9}" and "e\u{301}",
    /// it drops one without a word. Here that is a failure.
    private init?(_ parsed: Any) {
        switch parsed {
        case is NSNull: self = .null
        case let value as NSNumber: self = CFGetTypeID(value) == CFBooleanGetTypeID() ? .bool(value.boolValue) : .number(value.doubleValue)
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

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    var string: String? { if case .string(let value) = self { value } else { nil } }
    var object: [String: JSONValue]? { if case .object(let value) = self { value } else { nil } }

    /// The whole value, laid out for reading.
    var written: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) }
    }
}

/// How many names a JSON text has: behind each there is a colon, and no other stands outside a string.
private struct NameCount {
    private(set) var value = 0

    /// `nil` for another encoding than UTF-8: only that has no zero bytes.
    init?(in json: Data) {
        var isInString = false, isEscaped = false
        for byte in json {
            switch byte {
            case 0: return nil
            case _ where isEscaped: isEscaped = false
            case UInt8(ascii: "\\"): isEscaped = isInString
            case UInt8(ascii: "\""): isInString.toggle()
            case UInt8(ascii: ":") where !isInString: value += 1
            default: break
            }
        }
    }
}
