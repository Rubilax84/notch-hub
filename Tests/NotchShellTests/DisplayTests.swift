import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

private let working = HubSignal.busy(.ongoing, "1")

/// From what a Mac reports to where the hub stands, for every display we know the measures of.
struct DisplayTests {
    private func surface(_ report: Report, _ signal: HubSignal = working) -> Surface? {
        PlacementPolicy.place(on: [report.screen], signal: signal, pointer: .zero, current: nil).surfaces[9]
    }

    private func isInWholePoints(_ frame: CGRect) -> Bool { frame == frame.integral }

    @Test(arguments: Report.notches)
    func aNotchIsTakenAsItIs(report: Report) throws {
        #expect(surface(report) == .notch(report.hole))
        #expect(surface(report, HubSignal.quiet) == .notch(report.hole))
        for compact in [SurfaceLayout.Compact.nothing, .dot, .glance] {
            let layout = SurfaceLayout(surface: .notch(report.hole), compact: compact, floor: report.frame.minY)
            let closed = layout.windowFrame(isOpen: false), open = layout.windowFrame(isOpen: true)
            #expect(layout.cameraWidth == report.gap.width && layout.rowHeight(isOpen: false) == report.gap.height)
            #expect(isInWholePoints(closed) && isInWholePoints(open))
            #expect(closed.contains(report.hole) && open.contains(closed))
            #expect(report.frame.contains(open))
            #expect(closed.height < report.gap.height + 1) // the wings end where the menu bar does
            #expect(closed.width < layout.compactWidth + 2 * layout.flare(isOpen: false) + 3) // and nothing is in the way of its icons
            // What is drawn stays where it is when the window takes the other size.
            for window in [closed, open] {
                #expect(window.midX + layout.topInWindow.width == report.hole.midX && window.maxY - layout.topInWindow.height == report.hole.maxY)
            }
        }
    }

    @Test(arguments: Report.islands)
    func anIslandIsNeverCovered(report: Report) throws {
        let surface = try #require(surface(report))
        #expect(surface == .capsule(below: CGPoint(x: report.hole.midX, y: report.frame.maxY - 45)))
        for isOpen in [false, true] {
            let window = SurfaceLayout(surface: surface, compact: .glance, floor: report.frame.minY).windowFrame(isOpen: isOpen)
            #expect(window.maxY <= report.frame.maxY - 45 && !window.intersects(report.hole))
            #expect(isInWholePoints(window) && report.frame.contains(window))
        }
        #expect(self.surface(report, HubSignal.quiet) == nil)
    }

    /// Also on a Mac with a notch, at a scale that leaves the notch above the picture.
    @Test(arguments: Report.plain)
    func withoutACameraItIsTheCapsule(report: Report) throws {
        #expect(report.camera == nil)
        let surface = try #require(surface(report))
        #expect(surface == .capsule(below: CGPoint(x: report.frame.midX, y: report.frame.maxY)))
        #expect(report.frame.contains(SurfaceLayout(surface: surface, compact: .glance, floor: report.frame.minY).windowFrame(isOpen: true)))
        #expect(self.surface(report, HubSignal.quiet) == nil)
    }

    @Test func aHiddenMenuBarLeavesTheIslandFree() {
        let report = Report(name: "", size: CGSize(width: 1512, height: 993), gap: CGSize(width: 59, height: 40))
        #expect(report.camera == .island(below: CGPoint(x: report.hole.midX, y: report.hole.minY)))
    }

    /// Half of what makes a camera is none.
    @Test func aNotchIsToldFromAnIslandAndFromNothing() {
        let notch = Camera.notch(CGRect(x: 663, y: 950, width: 185, height: 32)), island = Camera.island(below: .zero)
        #expect(Displays.haveNotch([nil, notch]) && !Displays.haveNotch([nil, island]) && !Displays.haveNotch([]))
    }

    @Test func withoutTheSafeAreaOrOneSideThereIsNoCamera() {
        let frame = CGRect(x: 0, y: 0, width: 1512, height: 982), side = CGRect(x: 0, y: 950, width: 663.5, height: 32)
        #expect(Camera(display: frame, visible: frame, safeTop: 32, left: side, right: side) != nil)
        #expect(Camera(display: frame, visible: frame, safeTop: 0, left: side, right: side) == nil)
        #expect(Camera(display: frame, visible: frame, safeTop: 32, left: nil, right: side) == nil)
        #expect(Camera(display: frame, visible: frame, safeTop: 32, left: side, right: nil) == nil)
    }
}

/// What is really drawn, point by point.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct DrawnDisplayTests {
    private func surface(_ report: Report, _ signal: HubSignal) throws -> SurfaceController {
        let place = try #require(PlacementPolicy.place(on: [report.screen], signal: signal, pointer: .zero, current: nil).surfaces[9])
        return SurfaceController(screen: report.screen, surface: place, signal: signal, onChange: { _, _ in }) { _, _ in Color.clear.frame(height: 100) }
    }

    @Test(arguments: Report.notches)
    func quietIsTheNotchToTheHalfPoint(report: Report) async throws {
        let surface = try surface(report, HubSignal.quiet)
        defer { surface.remove() }
        let drawing = try Drawing(#require(surface.panel))
        #expect(drawing.bounds { $0.alphaComponent > 0.5 } == report.hole)
    }

    /// Nothing is cut, and it stands as far from one end as from the other.
    @Test(arguments: Report.islands, [("Claude work 100%", 6.0), ("7", 6), (nil, 5)] as [(String?, CGFloat)])
    func theCapsuleHoldsItsWords(report: Report, words: (text: String?, margin: CGFloat)) async throws {
        let glance = Glance(urgency: .news, symbol: "circle.fill", color: .blue, text: nil, words: words.text, label: "Busy")
        let surface = try surface(report, HubSignal(title: "Hub", glance: glance))
        defer { surface.remove() }
        let layout = surface.model.layout
        try await Task.sleep(for: .milliseconds(400))
        let row = CGRect(
            x: layout.top.x - layout.compactWidth / 2, y: layout.top.y - layout.rowHeight(isOpen: false),
            width: layout.compactWidth, height: layout.rowHeight(isOpen: false)
        )
        let drawing = try Drawing(#require(surface.panel))
        let ink = try #require(drawing.bounds(in: row.insetBy(dx: 3, dy: 3), where: isBright))
        #expect(ink.minX - row.minX >= words.margin && row.maxX - ink.maxX >= words.margin, "\(ink) in \(row)")
        #expect(abs((ink.minX - row.minX) - (row.maxX - ink.maxX)) <= 3, "\(ink) is not in the middle of \(row)")
    }

    /// Three figures are the most there is.
    @Test(arguments: Report.notches, ["12", "100"])
    func theWingsHoldTheirSymbolAndNumber(report: Report, number: String) async throws {
        let surface = try surface(report, HubSignal.busy(.news, number))
        defer { surface.remove() }
        let panel = try #require(surface.panel), layout = surface.model.layout
        try await Task.sleep(for: .milliseconds(400))
        let row = CGRect(
            x: layout.top.x - layout.compactWidth / 2, y: layout.top.y - layout.rowHeight(isOpen: false),
            width: layout.compactWidth, height: layout.rowHeight(isOpen: false)
        )
        let (left, right) = (row.divided(atDistance: 28, from: .minXEdge).slice, row.divided(atDistance: 28, from: .maxXEdge).slice)
        let drawing = try Drawing(panel)
        for wing in [left, right] {
            let ink = try #require(drawing.bounds(in: wing, where: isBright), "an empty wing")
            #expect(ink.height > 6 && ink.width > 6)
            #expect(abs(ink.midY - wing.midY) <= 1 && abs(ink.midX - wing.midX) <= 1, "\(ink) is not in the middle of \(wing)")
            #expect(wing.insetBy(dx: 3, dy: 2).contains(ink), "\(ink) fills \(wing)")
        }
        #expect(drawing.bounds(in: row.insetBy(dx: 28, dy: 0), where: isBright) == nil, "something stands behind the camera")
    }

    /// The longest words the row has to hold.
    @Test(arguments: Report.notches)
    func theOpenRowCutsNothing(report: Report) async throws {
        func row(_ report: Report) async throws -> (title: CGRect, menu: CGRect, row: CGRect) {
            let signal = HubSignal.busy(.waiting, "12", attention: Attention(id: UUID(), title: "Permission", detail: "12 of 12", announcement: ""))
            let surface = try surface(report, signal)
            defer { surface.remove() }
            surface.handle(.called)
            try await Task.sleep(for: .milliseconds(900))
            let layout = surface.model.layout, width = SurfaceLayout.openWidth
            let row = CGRect(x: layout.top.x - width / 2, y: layout.top.y - layout.rowHeight(isOpen: true), width: width, height: layout.rowHeight(isOpen: true))
            let side = (width - layout.cameraWidth) / 2
            let drawing = try Drawing(#require(surface.panel))
            #expect(drawing.bounds(in: row.insetBy(dx: side, dy: 0), where: isBright) == nil, "something stands behind the camera")
            return (
                try #require(drawing.bounds(in: row.divided(atDistance: side, from: .minXEdge).slice, where: isBright)),
                try #require(drawing.bounds(in: row.divided(atDistance: side, from: .maxXEdge).slice, where: isBright)), row
            )
        }
        let here = try await row(report)
        // Where there is room for everything.
        let free = try await row(Report(name: "", size: CGSize(width: 1512, height: 982), gap: CGSize(width: 160, height: 35)))
        #expect(abs(here.title.width - free.title.width) <= 1 && abs(here.title.height - free.title.height) <= 1, "\(here.title) in place of \(free.title)")
        #expect(abs(here.menu.width - free.menu.width) <= 1, "\(here.menu) in place of \(free.menu)")
        #expect(abs(here.title.midY - here.row.midY) <= 2)
    }

    /// The longest name of a page, beside the way back.
    @Test(arguments: Report.notches)
    func theTitleOfAPageFitsBesideTheCamera(report: Report) async throws {
        func title(_ report: Report) async throws -> CGRect {
            let place = try #require(PlacementPolicy.place(on: [report.screen], signal: .quiet, pointer: .zero, current: nil).surfaces[9])
            let surface = SurfaceController(screen: report.screen, surface: place, signal: .quiet, onChange: { _, _ in }) { _, _ in
                Color.clear.frame(height: 60).hubTitle("Sessions", back: {})
            }
            defer { surface.remove() }
            surface.handle(.clicked)
            try await Task.sleep(for: .milliseconds(900))
            let layout = surface.model.layout, width = SurfaceLayout.openWidth, height = layout.rowHeight(isOpen: true)
            let left = CGRect(x: layout.top.x - width / 2, y: layout.top.y - height, width: (width - layout.cameraWidth) / 2, height: height)
            let drawing = try Drawing(#require(surface.panel))
            return try #require(drawing.bounds(in: left, where: isBright))
        }
        let here = try await title(report), free = try await title(Report(name: "", size: CGSize(width: 1512, height: 982), gap: CGSize(width: 160, height: 35)))
        #expect(free.width > 60 && abs(here.width - free.width) <= 1, "\(here) in place of \(free)")
    }

    private nonisolated func isBright(_ color: NSColor) -> Bool { max(color.redComponent, color.greenComponent, color.blueComponent) > 0.45 && color.alphaComponent > 0.9 }
}

/// A window as it is drawn, with its points in screen coordinates.
@MainActor
struct Drawing {
    let bitmap: NSBitmapImageRep
    private let frame: CGRect
    private let scale: CGFloat

    init(_ panel: NSPanel) throws {
        let view = try #require(panel.contentView)
        view.layoutSubtreeIfNeeded()
        bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        frame = panel.frame
        scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
    }

    /// The smallest rectangle with every point that `belongs`.
    func bounds(in area: CGRect? = nil, where belongs: (NSColor) -> Bool) -> CGRect? {
        let area = area ?? frame
        var found = CGRect.null
        for y in Int(((frame.maxY - area.maxY) * scale).rounded())..<Int(((frame.maxY - area.minY) * scale).rounded()) {
            for x in Int(((area.minX - frame.minX) * scale).rounded())..<Int(((area.maxX - frame.minX) * scale).rounded()) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), belongs(color) else { continue }
                found = found.union(CGRect(x: frame.minX + CGFloat(x) / scale, y: frame.maxY - CGFloat(y + 1) / scale, width: 1 / scale, height: 1 / scale))
            }
        }
        return found.isNull ? nil : found
    }
}
