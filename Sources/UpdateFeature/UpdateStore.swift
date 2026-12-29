import HubStyle
import NotchShell
import Observation
import SwiftUI

/// The version that waits for the user, and the way of a click to whoever installs it.
@MainActor @Observable
public final class UpdateStore {
    public private(set) var waiting: String?
    public var looksByItself: Bool { didSet { updater.looksByItself = looksByItself } }
    /// The same for the hub. Whoever has turned the looking off is not reminded there; the settings go on telling of it.
    var offered: String? { looksByItself ? waiting : nil }
    /// The version that was in the hub while it was open.
    private(set) var seen: String?
    /// What the closed notch has still to tell of.
    var unseen: String? { offered == seen ? nil : offered }
    @ObservationIgnored private let updater: any Updater

    public init(_ updater: any Updater) {
        self.updater = updater
        looksByItself = updater.looksByItself
    }

    public func start() {
        updater.start { [weak self] version in withAnimation(Motion.change) { self?.waiting = version } }
    }

    public func check() { updater.check() }
    func closed() { seen = offered }
}
