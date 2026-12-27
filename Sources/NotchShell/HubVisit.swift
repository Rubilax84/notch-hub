import CoreGraphics

/// One stay of the user in the overview of one display, from its opening to its closing. While something wants attention it goes on
/// underneath. A content that remembers where the user was remembers it for the visit.
public struct HubVisit: Hashable, Sendable {
    public private(set) var display: CGDirectDisplayID = 0
    private var number = 0

    public init() {}
    init(on display: CGDirectDisplayID) { self.display = display }

    var next: HubVisit {
        var next = self
        next.number += 1
        return next
    }
}
