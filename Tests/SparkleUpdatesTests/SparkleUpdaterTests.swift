import Foundation
import Sparkle
@testable import SparkleUpdates
import Testing
import TestSupport

/// What Sparkle installs and refuses is checked on a built app: scripts/check-update.py.
@MainActor
struct SparkleUpdaterTests {
    private let home: ScratchHome
    init() throws { home = try ScratchHome() }

    private func bundle(_ keys: [String]) throws -> Bundle {
        let app = home.url.appending(path: UUID().uuidString + ".app"), facts = Dictionary(uniqueKeysWithValues: keys.map { ($0, "x") })
        let file = app.appending(path: "Contents/Info.plist")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: facts, format: .xml, options: 0).write(to: file)
        return try #require(Bundle(url: app))
    }

    @Test func onlyABuildThatKnowsWhereFromAndWhoseHasUpdates() throws {
        #expect(try SparkleUpdater(for: bundle(["SUFeedURL", "SUPublicEDKey"])) != nil)
        for keys in [[], ["SUFeedURL"], ["SUPublicEDKey"]] { #expect(try SparkleUpdater(for: bundle(keys)) == nil) }
    }

    @Test(arguments: [true, false])
    func aWindowComesByItselfOnlyInFocus(isInFocus: Bool) throws {
        let updater = try #require(try SparkleUpdater(for: bundle(["SUFeedURL", "SUPublicEDKey"])))
        #expect(updater.supportsGentleScheduledUpdateReminders)
        #expect(updater.standardUserDriverShouldHandleShowingScheduledUpdate(SUAppcastItem.empty(), andInImmediateFocus: isInFocus) == isInFocus)
    }

    @Test func onlyAVersionWithoutAWindowWaitsUntilItIsAnswered() throws {
        let updater = try #require(try SparkleUpdater(for: bundle(["SUFeedURL", "SUPublicEDKey"])))
        var told: [String?] = []
        updater.tell = { told.append($0) }
        updater.found("0.3.0", hasWindow: false)
        updater.found("0.3.0", hasWindow: true)
        updater.found("0.4.0", hasWindow: false)
        updater.standardUserDriverWillFinishUpdateSession()
        #expect(told == ["0.3.0", nil, "0.4.0", nil])
    }
}
