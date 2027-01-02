import AppKit
import CodeFeature
import CodeHosts
import GitHubCode
import GitLabCode
import HubKit
import MacNews

extension HubModule {
    /// Requests and builds of every host that somebody is signed in to on this Mac.
    static func code(_ putAway: PutAway, isHeardElsewhere: @escaping @MainActor @Sendable () -> Bool) -> HubModule {
        let changes = ModuleChanges()
        let gitHub = GitHubLogins(), gitLab = GitLabLogins()
        let store = CodeStore(hosts: { gitHub.all() + gitLab.all() }, news: MacNews(isHeardElsewhere: isHeardElsewhere), putAway: putAway) { changes.tell() }
        return .code(store, changes: changes, needs: "Needs gh or glab, signed in.") { NSWorkspace.shared.open($0) }
    }
}
