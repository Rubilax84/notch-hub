import ClaudeAdapter
import Foundation
import Testing
import TestSupport

struct ConfigFoldersTests {
    @Test func tellsEveryFolderByThePathClaudeIsGiven() throws {
        let home = try ScratchFolder()
        for name in ["elsewhere", ".claude-work", ".claudette"] {
            try FileManager.default.createDirectory(at: home.file(name), withIntermediateDirectories: false)
        }
        try FileManager.default.createSymbolicLink(at: home.file(".claude"), withDestinationURL: home.file("elsewhere"))
        let folders = ClaudeConfigFolders(home: home.url)
        #expect(Set(folders.all().map(\.path)) == [home.file(".claude").path, home.file(".claude-work").path], "a link is not followed")
        #expect(Set(folders.all().map { folders.profile(of: $0.path) }) == [nil, "work"])
        #expect(ClaudeConfigFolders(home: URL(filePath: "/nowhere")).all().isEmpty)
    }
}
