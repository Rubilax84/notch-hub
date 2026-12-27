import Foundation

/// Any JSON, kept as it came.
enum JSONValue: Encodable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init?(parsing data: Data) {
        guard let parsed = try? JSONSerialization.jsonObject(with: data) else { return nil }
        self.init(parsed)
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
