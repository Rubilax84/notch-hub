/// What a tool does, by the name its agent has for it, for whoever tells of a request elsewhere than on its card.
enum AskedTool {
    case command, editFile, editFiles, read, fetch, search
    /// Nobody here knows what it does.
    case other

    init(_ name: String) {
        self = switch name {
        case "Bash": .command
        case "Edit", "MultiEdit", "Write", "NotebookEdit": .editFile
        case "apply_patch": .editFiles
        case "Read": .read
        case "WebFetch": .fetch
        case "WebSearch": .search
        default: .other
        }
    }
}
