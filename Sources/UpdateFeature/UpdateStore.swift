import HubStyle
import NotchShell
import Observation
import SwiftUI

/// The version that waits for the user, and the way of a click to whoever installs it.
@MainActor @Observable
public final class UpdateStore {
    public private(set) var waiting: String?
    public var looksByItself: Bool { didSet { updater.looksByItself = looksByItself } }
    /// The version that was in the hub while it was open.
    private(set) var seen: String?
    @ObservationIgnored private let updater: any Updater

    public init(_ updater: any Updater) {
        self.updater = updater
        looksByItself = updater.looksByItself
    }

    public func start() {
        updater.start { [weak self] version in withAnimation(Motion.change) { self?.waiting = version } }
    }

    public func check() { updater.check() }
    func closed() { seen = waiting }
}
