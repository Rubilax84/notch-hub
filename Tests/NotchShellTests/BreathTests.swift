@testable import NotchShell
import SwiftUI
import Testing

/// The figures of the light, not how smoothly it moves: that is only judged live.
struct BreathTests {
    @Test(arguments: [(true, 0.6), (false, 0)]) func breathesTwiceAndLeavesWhatLasts(staysLit: Bool, rest: Double) {
        let breath = Breath(hue: 0.1, staysLit: staysLit)
        func isNear(_ time: Double, _ power: Double) -> Bool { abs(breath.power(at: time) - power) < 0.01 }
        #expect(isNear(0, 0) && isNear(0.3, 0), "the strip grows first")
        #expect(isNear(1.25, 1) && isNear(2.2, 0.5) && isNear(Breath.fade, 1), "in, out and in again")
        #expect(isNear(Breath.length, rest) && isNear(Breath.length + 5, rest))
        for step in 0..<Int(Breath.length * 100) { #expect(abs(breath.power(at: Double(step + 1) / 100) - breath.power(at: Double(step) / 100)) < 0.02, "no leap") }
    }

    @Test func whatStaysBreathesBetweenTwoLevels() {
        let whole = stride(from: 0.0, through: Breath.calmLength, by: 0.01).map(Breath.calmPower)
        #expect(abs(whole[0] - Breath.calmPower) < 0.0001 && abs(Breath.calmPower(at: Breath.calmLength) - Breath.calmPower) < 0.0001, "where the light has settled")
        #expect(abs(Breath.calmPower(at: Breath.calmLength / 2) - 0.28) < 0.0001 && whole.allSatisfy { (0.2799...0.6001).contains($0) }, "never out, and never brighter than it was")
        #expect(zip(whole, whole.dropFirst()).allSatisfy { abs($0 - $1) < 0.003 }, "no leap")
    }

    @Test func theCalmGlowHasOneColour() {
        let calm = Breath(hue: 0.1, staysLit: true), places = stride(from: 0.0, through: 1, by: 0.1).map { calm.shade(at: $0, time: Breath.length) }
        #expect(places.allSatisfy { abs($0.hue - 0.1) < 0.0001 && abs($0.light - 0.8) < 0.0001 })
    }

    @Test(arguments: [0.0, 0.09, 0.592, 0.995]) func itsShadesStayWithTheColour(hue: Double) {
        let breath = Breath(hue: hue, staysLit: false)
        for step in 0...400 {
            let shade = breath.shade(at: Double(step % 21) / 20, time: Double(step) / 100), away = abs(shade.hue - hue)
            #expect(min(away, 1 - away) <= Breath.spread + 0.0001 && (0...1).contains(shade.hue) && (0...1).contains(shade.light))
        }
    }

    @Test func theContourRunsFromOneUpperEndToTheOther() {
        let rect = CGRect(x: 0, y: 0, width: 253, height: 52), notch = NotchShape(flare: 6, bottomRadius: 9, roundsTop: false).contour(in: rect)
        #expect(notch.currentPoint == CGPoint(x: 253, y: 0))
        let middle = notch.trimmedPath(from: 0.495, to: 0.505).boundingRect
        #expect(abs(middle.midX - 126.5) < 0.5 && middle.midY == 52, "half of it is the middle of the bottom")
        #expect(notch.boundingRect == rect && !notch.trimmedPath(from: 0, to: 0.02).isEmpty && notch.trimmedPath(from: 0, to: 0.02).boundingRect.minX < 1)
        let pill = CGRect(x: 0, y: 0, width: 160, height: 26), capsule = NotchShape(flare: 0, bottomRadius: 13, roundsTop: true).contour(in: pill)
        #expect(capsule.boundingRect == pill && capsule.currentPoint == CGPoint(x: 80, y: 0))
        #expect(abs(capsule.trimmedPath(from: 0.49, to: 0.51).boundingRect.midX - 80) < 0.5 && capsule.trimmedPath(from: 0.2, to: 0.3).boundingRect.maxX < 80, "down on the left")
    }
}
