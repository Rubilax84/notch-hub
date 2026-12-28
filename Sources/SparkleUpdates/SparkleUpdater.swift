import Foundation
import Sparkle
import UpdateFeature

/// New versions by Sparkle: it looks for them, asks, checks the signature, installs and starts the app again. Where from and whose
/// signature is in Info.plist, written by build-app.sh into a build to give away only.
@MainActor
public final class SparkleUpdater: NSObject, Updater, @preconcurrency SPUStandardUserDriverDelegate {
    private var tell: @MainActor (String?) -> Void = { _ in }
    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)

    /// `nil` for a build that knows no place for updates.
    public init?(for bundle: Bundle = .main) {
        guard bundle.object(forInfoDictionaryKey: "SUFeedURL") != nil, bundle.object(forInfoDictionaryKey: "SUPublicEDKey") != nil else { return nil }
        super.init()
    }

    public var looksByItself: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    public func start(tell: @escaping @MainActor (String?) -> Void) {
        self.tell = tell
        // The languages of the user are nobody's business, and every request would name them.
        controller.updater.httpHeaders = ["Accept-Language": "en"]
        controller.startUpdater()
    }

    public func check() { controller.checkForUpdates(nil) }

    // MARK: When a window may come up by itself

    public var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Only right after the start or a long pause. At any other time it would come up behind the windows of others, so the hub names the version.
    public func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { immediateFocus }

    public func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        found(update.displayVersionString, hasWindow: handleShowingUpdate)
    }

    public func standardUserDriverWillFinishUpdateSession() { tell(nil) }

    func found(_ version: String, hasWindow: Bool) { tell(hasWindow ? nil : version) }
}
