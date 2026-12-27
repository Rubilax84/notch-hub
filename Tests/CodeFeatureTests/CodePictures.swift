import AppKit
@testable import CodeFeature
@testable import CodeHosts
import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Pictures to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter CodePictures
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil))
struct CodePictures {
    private static let now = Date.now

    private static func item(
        _ number: Int, _ title: String, _ state: CodeBuild.State?, _ standing: CodeRequest.Standing = .open, role: CodeRequest.Role = .author, isDraft: Bool = false,
        host: String = "GitHub", project: String = "acme/rocket", ago minutes: Double
    ) -> CodeItem {
        CodeDesk.item(number, title, state, standing, role: role, isDraft: isDraft, host: host, project: project, ago: minutes, since: role == .reviewer && host == "GitHub" ? minutes * 3 : nil, from: now)
    }

    private static let calm = [item(41, "Paint the hull", .passed, ago: 50), item(39, "Quieter pumps", nil, isDraft: true, ago: 2000), item(12, "Try another fuel", .unknown, ago: 900)]

    private static func reports(_ kind: String) -> (gitHub: CodeReport, gitLab: CodeReport?) {
        switch kind {
        case "failed":
            (CodeReport(mine: [item(42, "Count down in seconds", .failed, ago: 3), item(41, "Paint the hull", .running, ago: 1)], asked: [], builds: [CodeDesk.branch(.failed, ago: 26, from: now)]), nil)
        case "reviews":
            (CodeReport(mine: calm, asked: [item(77, "Land on the other side of the moon", .passed, role: .reviewer, project: "acme/moon", ago: 12), item(78, "Softer seats", .running, role: .reviewer, ago: 95)], builds: []), nil)
        case "both":
            (CodeReport(mine: [item(42, "Count down in seconds and tell everyone in the building about it", .passed, .changesRequested, ago: 14), item(40, "Bigger windows", .passed, .ready, ago: 180)] + calm, asked: [], builds: []),
             CodeReport(mine: [item(7, "New engine", .running, host: "GitLab", project: "acme/engines/liquid-fuel-and-other-things", ago: 4), item(9, "Old engine", .passed, .conflict, host: "GitLab", project: "acme/engines", ago: 1500)], asked: [], builds: [CodeDesk.branch(.passed, project: "acme/fuel", host: "GitLab", ago: 33, from: now)], isPartial: true))
        case "many":
            (CodeReport(mine: (1...7).map { item($0, "Request number \($0)", $0 % 2 == 0 ? .failed : .passed, $0 % 2 == 0 ? .open : .ready, ago: Double($0 * 7)) } + calm, asked: (50...53).map { item($0, "Please look at \($0)", .passed, role: .reviewer, ago: Double($0)) }, builds: []), nil)
        case "ready": (CodeReport(mine: [item(40, "Bigger windows", .passed, .ready, ago: 180)], asked: [], builds: []), nil)
        case "running": (CodeReport(mine: [item(40, "Bigger windows", .running, ago: 2)] + calm, asked: [], builds: []), nil)
        case "crowd":
            (CodeReport(mine: [item(1, "Count down in seconds and tell everyone in the building about it", .passed, .changesRequested, project: "acme/a-project-with-a-name-that-does-not-end", ago: 14)] + (2...130).map { item($0, "Request \($0)", .passed, .ready, ago: Double($0)) }, asked: (200...320).map { item($0, "Look at \($0)", .passed, role: .reviewer, ago: Double($0)) }, builds: []), nil)
        case "trouble": (CodeReport(mine: [], asked: [], builds: [], isPartial: true), CodeReport(mine: [], asked: [], builds: [], isPartial: true))
        default: (CodeReport(mine: calm, asked: [], builds: [CodeDesk.branch(.passed, ago: 40, from: now)]), nil)
        }
    }

    @Test(arguments: ["calm", "failed", "reviews", "ready", "running", "both", "many", "crowd", "trouble"], [false, true])
    func code(kind: String, isContrast: Bool) async throws {
        let gitHub = FakeHost(), gitLab = FakeHost("GitLab"), told = Self.reports(kind)
        let desk = told.gitLab == nil ? CodeDesk(gitHub) : CodeDesk(gitHub, gitLab)
        desk.now = Self.now
        let shell = desk.shell(isContrast: isContrast)
        #expect(await eventually { desk.waited.count == 1 })
        gitHub.say(.told(told.gitHub))
        if let report = told.gitLab { gitLab.say(.told(report)) }
        desk.pass(300)
        #expect(await eventually { desk.waited.count == 2 })
        let name = kind + (isContrast ? "-contrast" : "")
        try await draw(name + "-closed", shell)
        shell.surfaces.values.forEach { $0.handle(.clicked) }
        try await draw(name, shell)
        let tile = try #require(CodeSummary(desk.store.list, troubles: desk.store.troubles)?.spoken(at: .now).prefix(12))
        for surface in shell.surfaces.values { try #require(surface.panel?.button(String(tile))).press() }
        try await draw(name + "-page", shell)
        if kind == "both" {
            for surface in shell.surfaces.values { try #require(surface.panel?.button("Everything else")).press() }
            try await draw(name + "-page-unfolded", shell)
        }
        shell.surfaces.values.forEach { $0.remove() }
    }

    private func draw(_ name: String, _ shell: NotchShell<AnyView>) async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!)
        try await Task.sleep(for: .milliseconds(900))
        for (id, surface) in shell.surfaces {
            guard let content = surface.panel?.contentView, let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { continue }
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-\(id == 9 ? "notch" : "capsule").png"))
        }
    }
}
