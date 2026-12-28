import Foundation
import Transport

extension Envelope {
    /// All that a hook on a server may say beside the request itself.
    private static let known: Set = ["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_ENTRYPOINT"]

    /// `KEY=value` for each label, an empty one, and the request as it was found, all but the last with a zero behind it.
    /// `nil` for anything else: with a label that is not understood nobody knows what is asked.
    init?(reading payload: Data) {
        var rest = payload[...], labels: [String: String] = [:]
        while let end = rest.firstIndex(of: 0) {
            let label = rest[..<end]
            rest = rest[(end + 1)...]
            if label.isEmpty {
                self.init(body: Data(rest), labels: labels)
                return
            }
            guard let text = String(data: label, encoding: .utf8), let equals = text.firstIndex(of: "=") else { return nil }
            let name = String(text[..<equals])
            guard Self.known.contains(name), labels.updateValue(String(text[text.index(after: equals)...]), forKey: name) == nil else { return nil }
        }
        return nil
    }
}
