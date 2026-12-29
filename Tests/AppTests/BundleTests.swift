import Foundation
@testable import NotchHub
import Testing
import TestSupport

/// What `build-app.sh` says of the app to macOS.
struct BundleTests {
    /// The words of the app are English. Told so, macOS writes its numbers, times and units with English words as well, in the way of the
    /// user's region. Not told, it takes the language of the Mac, and "Resets вт 23:25" stands on the screen.
    @Test func theAppIsInOneLanguage() throws {
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../scripts/build-app.sh")
        let parts = try String(contentsOf: script, encoding: .utf8).components(separatedBy: "Info.plist\" <<P\n")
        let facts = try #require(parts.last?.components(separatedBy: "\nP\n").first)
        let folder = try ScratchFolder(), app = folder.file("Hub.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
        try Data(facts.utf8).write(to: app.appending(path: "Contents/Info.plist"))
        let bundle = try #require(Bundle(url: app))
        #expect(bundle.bundleIdentifier != nil && bundle.developmentLocalization == "en")
    }

    /// "How to open.txt" sends people to places in the settings: they have to be called so there.
    @Test @MainActor func theGuideNamesWhatIsInTheSettings() throws {
        let guide = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../docs/how-to-open.txt"), encoding: .utf8)
        #expect(guide.contains("turn off \(ConnectionWords.claude.offer.agent) and \(ConnectionWords.codex.offer.agent) under Sessions"))
        #expect(guide.contains("remove your servers, if any, under Servers"))
        #expect(!guide.contains("\"Connect Claude\""))
    }
}
