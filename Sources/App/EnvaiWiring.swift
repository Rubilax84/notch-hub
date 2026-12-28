import AppKit
import EnvaiAdapter
import HubKit
import QuarantineFeature
import Transport

extension HubModule {
    /// envai's quarantine. `isShown`: whether a display has room for the hub, without which envai is to tell its notices in its own way.
    static func envai(isShown: @escaping @MainActor @Sendable () -> Bool) -> HubModule {
        let changes = ModuleChanges()
        // Not in the app: it could not name the app that it is a part of. build-app.sh puts it beside it.
        let helper = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "envai/notch-envai", directoryHint: .notDirectory)
        let keeper = EnvaiKeeper(
            helper: FileManager.default.isExecutableFile(atPath: helper.path(percentEncoded: false)) ? helper : nil,
            meetingIn: SocketFolder(.applicationSupportDirectory.appending(path: "NotchHub/envai", directoryHint: .isDirectory)),
            canShow: { await isShown() }
        )
        let starts = StartStore(keeper: keeper) { changes.tell() }
        return .quarantine(QuarantineStore(keeper: keeper) { changes.tell() }, starts: starts, changes: changes) { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }
}
