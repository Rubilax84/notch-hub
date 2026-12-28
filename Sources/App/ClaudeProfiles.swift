import ClaudeAdapter
import ClaudeProgram

extension ClaudeProfile {
    /// Every folder on this Mac that is called as Claude's are.
    static func all(in folders: ClaudeConfigFolders = ClaudeConfigFolders()) -> [ClaudeProfile] {
        folders.all().map { ClaudeProfile(folder: $0, name: folders.profile(of: $0.path)) }
    }
}
