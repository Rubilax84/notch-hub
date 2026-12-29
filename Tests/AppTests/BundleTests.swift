import Foundation
@testable import NotchHub
import Testing
import TestSupport

/// What `build-app.sh` says of the app to macOS.
struct BundleTests {
    /// The words of the app are English. Told so, macOS writes its numbers, times and units with English words as well, in the way of the
    /// user's region. Not told, it takes the language of the Mac, and "Resets вт 23:25" stands on the screen.
    @Test func theAppIsInOneLanguage() throws {
        let facts = try facts()
        let folder = try ScratchFolder(), app = folder.file("Hub.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
        try Data(facts.utf8).write(to: app.appending(path: "Contents/Info.plist"))
        let bundle = try #require(Bundle(url: app))
        #expect(bundle.bundleIdentifier != nil && bundle.developmentLocalization == "en")
    }

    /// macOS shows these words when it asks for the first time, and without them it refuses unasked.
    @Test func theAppSaysWhatItControlsATerminalFor() throws {
        let words = try #require((try PropertyListSerialization.propertyList(from: Data(try facts().utf8), format: nil) as? [String: Any])?["NSAppleEventsUsageDescription"] as? String)
        #expect(words.contains("brings up its tab") && words.contains("never reads") && words.contains("never types"))
    }

    /// With a team of Apple's and without one: only the second needs to load a framework that is signed otherwise.
    @Test(arguments: [("hub", []), ("hub-without-team", ["com.apple.security.cs.disable-library-validation"])] as [(String, Set<String>)])
    func theAppMayAskToControlATerminalHoweverItIsSigned(name: String, more: Set<String>) throws {
        let rights = try PropertyListSerialization.propertyList(from: Data(try Repository.text("scripts/\(name).entitlements").utf8), format: nil) as? [String: Bool]
        #expect(rights.map { Set($0.filter(\.value).keys) } == more.union(["com.apple.security.automation.apple-events"]))
        #expect(try Repository.text("scripts/build-app.sh").contains("may=\(name)\n"))
    }

    private func facts() throws -> String {
        let parts = try Repository.text("scripts/build-app.sh").components(separatedBy: "Info.plist\" <<P\n")
        return try #require(parts.last?.components(separatedBy: "\nP\n").first)
    }

    /// "How to open.txt" sends people to places in the settings: they have to be called so there.
    @Test @MainActor func theGuideNamesWhatIsInTheSettings() throws {
        let guide = try Repository.text("docs/how-to-open.txt")
        #expect(guide.contains("turn off \(ConnectionWords.claude.offer.agent) and \(ConnectionWords.codex.offer.agent) under Sessions"))
        #expect(guide.contains("remove your servers, if any, under Servers"))
        #expect(!guide.contains("\"Connect Claude\""))
    }
}
