import HubKit
import LoadCore
import NotchShell

extension HubModule {
    /// How hard the Mac works, and who is to blame.
    ///
    /// `source` is asked only while the section is on the screen, `strains` all the time.
    public static func load(from source: some LoadSource, strains: some StrainSource) -> HubModule {
        let changes = ModuleChanges()
        return load(LoadStore(source), StrainStore(strains) { changes.tell() }, changes: changes)
    }

    static func load(_ load: LoadStore, _ strain: StrainStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("load"), name: "Mac Load", changes: changes,
            run: { await strain.follow() },
            glance: { strain.shown.map(Glance.init) },
            section: ModuleSection(isEmpty: { false }) { _ in LoadView(store: load, strain: strain) }
        )
    }
}
