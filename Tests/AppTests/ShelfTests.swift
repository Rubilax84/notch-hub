import Foundation
@testable import NotchHub
import Testing
import TestSupport

@MainActor
struct ShelfTests {
    private func app(_ home: ScratchHome, _ files: [String]) throws -> Bundle {
        for file in ["Hub.app/Contents/Info.plist"] + files { try home.write(file) }
        return try #require(Bundle(url: home.url.appending(path: "Hub.app")))
    }

    @Test func anAppToGiveAwayHoldsItItself() throws {
        let home = try ScratchHome(), shelf = Shelf(of: try app(home, [".claude-plugin/marketplace.json", "Hub.app/Contents/Resources/.claude-plugin/marketplace.json"]))
        #expect(shelf.folder.path.hasSuffix("/Hub.app/Contents/Resources") && shelf.stays)
    }

    @Test func besideAnAppBuiltHere() throws {
        let home = try ScratchHome(), shelf = Shelf(of: try app(home, ["Hub.app/Contents/Resources/NotchHub.icns"]))
        #expect(shelf.folder.resolvingSymlinksInPath().path == home.url.resolvingSymlinksInPath().path)
    }

    /// The system's own volume can only be read, as a disk image can.
    @Test func nobodyIsToldOfAPlaceThatGoesAway() throws {
        let home = try ScratchHome(), here = try app(home, []), system = try #require(Bundle(path: "/System/Library/CoreServices/Finder.app"))
        #expect(!Shelf(of: system).stays && AgentConnection.all(Shelf(of: system)).isEmpty)
        #expect(AgentConnection.all(Shelf(of: here)).map(\.id) == ["claude", "codex"])
        withExtendedLifetime(home) {}
    }
}
