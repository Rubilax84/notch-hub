import Core
import HookRequests

/// Lays a tool's input out for reading: the fields that matter most as plain text, all the others as JSON.
/// Nothing is left out.
struct ToolInput {
    /// Fields shown as plain text, for the tools that have them. They have to be there.
    private static let plainFields = [
        "Bash": ["command"],
        "Write": ["file_path", "content"],
        "Edit": ["file_path", "old_string", "new_string"],
        "NotebookEdit": ["notebook_path", "new_source"],
    ]

    let tool: String
    let fields: [String: JSONValue]
    let links: Links
    /// Where it runs.
    let folder: String?

    /// `nil` when the input is not what the tool is known to take.
    var parts: [PermissionRequest.Part]? {
        guard let plain = Self.plainFields[tool] else {
            return JSONValue.object(fields).written.map { [.init(field: "input", $0)] + links.parts(of: fields, from: folder) }
        }
        var parts: [PermissionRequest.Part] = []
        for name in plain {
            guard let text = fields[name]?.string else { return nil }
            parts.append(.init(field: name, text))
        }
        // Without a command or a path there is nothing to say yes to.
        guard parts.first?.text.isEmpty == false else { return nil }
        parts.insert(contentsOf: links.parts(of: fields, from: folder), at: 1)
        for name in fields.keys.sorted() where !plain.contains(name) {
            guard let text = fields[name]?.written else { return nil }
            parts.append(.init(field: name, text))
        }
        return parts
    }
}
