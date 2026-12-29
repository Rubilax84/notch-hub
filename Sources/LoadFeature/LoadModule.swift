import HubKit
import HubStyle
import LoadCore
import NotchShell

extension HubModule {
    /// How hard the Mac works, and who is to blame.
    ///
    /// `source` is asked only while the tile or the page is on the screen, `uses` and `strains` all the time.
    public static func load(from source: some LoadSource, uses: some UseSource, strains: some StrainSource) -> HubModule {
        let changes = ModuleChanges()
        return load(LoadStore(source, uses: uses), StrainStore(strains) { changes.tell() }, changes: changes)
    }

    static func load(_ load: LoadStore, _ strain: StrainStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("load"), name: "Mac", changes: changes,
            run: {
                async let minute: Void = load.follow()
                await strain.follow()
                await minute
            },
            glance: { strain.shown.map(Glance.init) }, happenings: { strain.shown.map { [Happening($0)] } ?? [] },
            section: ModuleSection(tiles: { [.load(load, strain)] }) { _ in LoadPage(store: load, strain: strain) }
        )
    }
}

extension ModuleTile {
    static func load(_ load: LoadStore, _ strain: StrainStore) -> ModuleTile {
        ModuleTile(
            id: "load", width: .half, tint: strain.shown?.tint ?? Tint(Palette.cyan, Palette.blue), opensPage: true,
            label: { (load.sample ?? .expected).spoken(strain: strain.shown) }
        ) { _ in LoadTile(store: load, strain: strain) }
    }
}
