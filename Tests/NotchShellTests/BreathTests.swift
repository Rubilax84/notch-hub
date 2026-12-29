@testable import NotchShell
import SwiftUI
import Testing

/// The figures of the light, not how smoothly it moves: that is only judged live.
struct BreathTests {
    @Test(arguments: [true, false]) func breathesTwiceAndLeavesNothing(leavesEdge: Bool) {
        let breath = Breath(hue: 0.1, leavesEdge: leavesEdge)
        func isNear(_ time: Double, _ power: Double) -> Bool { abs(breath.power(at: time) - power) < 0.01 }
        #expect(isNear(0, 0) && isNear(0.3, 0), "the strip grows first")
        #expect(isNear(1.0375, 1) && isNear(1.725, 0.35) && isNear(2.4125, 1), "in, out and in again")
        #expect(isNear(breath.fade.upperBound, 0) && breath.power(at: Breath.length) == 0)
        #expect(breath.fade.upperBound <= Breath.length && breath.power(at: breath.fade.lowerBound) > 0.35)
    }

    @Test(arguments: [0.0, 0.09, 0.592, 0.995]) func itsShadesStayWithTheColour(hue: Double) {
        let breath = Breath(hue: hue, leavesEdge: false)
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
