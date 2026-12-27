import Foundation

/// How both hosts write.
public enum HostJSON {
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            // GitLab writes parts of a second as well. macOS 27 reads both forms with the first, which is promised nowhere.
            if let date = (try? Date(text, strategy: .iso8601)) ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) {
                return date
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a date"))
        }
        return try? decoder.decode(type, from: data)
    }
}

/// A list of which each entry stands for itself: one that is missing or not understood does not take the others with it.
public struct HostList<Element: Decodable>: Decodable {
    private struct Entry: Decodable {
        let value: Element?
        init(from decoder: any Decoder) throws { value = try? Element(from: decoder) }
    }

    public let entries: [Element]
    /// None had to be left out.
    public let isWhole: Bool

    public init(from decoder: any Decoder) throws {
        let all = try decoder.singleValueContainer().decode([Entry?].self)
        entries = all.compactMap { $0?.value }
        isWhole = entries.count == all.count
    }
}
