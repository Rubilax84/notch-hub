import Foundation
import Sparkle

/**
 * Updates an app bundle without a person: says yes to every question of Sparkle and tells how it ended.
 * scripts/check-update.py runs it to prove what the app would install and what it would refuse.
 *
 *     UpdateProbe <path of the app>      prints "installed", "nothing newer" or "refused: <why>"
 */
@MainActor
final class Yes: NSObject, SPUUserDriver {
    private func end(_ how: String) -> Never {
        print(how)
        exit(0)
    }

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        end("asked for permission to look")
    }
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}
    func showUpdateFound(
        with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void
    ) { reply(.install) }
    func showUpdateReleaseNotes(with data: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}
    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) { end("nothing newer") }
    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        let error = error as NSError
        let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError
        end("refused: \(error.code) \(error.localizedDescription) \(cause?.localizedDescription ?? "")")
    }
    func showDownloadInitiated(cancellation: @escaping () -> Void) {}
    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() {}
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { reply(.install) }
    func showInstallingUpdate(
        withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void
    ) {}
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
        end("installed")
    }
    func dismissUpdateInstallation() {}
    func showUpdateInFocus() {}
}

guard let app = CommandLine.arguments.dropFirst().first.flatMap(Bundle.init(path:)) else { exit(64) }
let updater = SPUUpdater(hostBundle: app, applicationBundle: app, userDriver: Yes(), delegate: nil)
do { try updater.start() } catch {
    print("refused: \(error.localizedDescription)")
    exit(0)
}
updater.checkForUpdates()
RunLoop.main.run(until: .now + 40)
print("no answer")
