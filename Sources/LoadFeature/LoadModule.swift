import HubKit
import HubStyle
import KeepAwake
import LoadCore
import NotchShell

extension HubModule {
    /// How hard the Mac works, and who is to blame; and whether it may fall asleep.
    ///
    /// `source` is asked only while the tile or the page is on the screen, `uses` and `strains` all the time. `awake` holds nothing once
    /// the module has ended.
    public static func load(from source: some LoadSource, uses: some UseSource, strains: some StrainSource, awake: AwakeKeeper) -> HubModule {
        let changes = ModuleChanges()
        return load(LoadStore(source, uses: uses), StrainStore(strains) { changes.tell() }, awake, changes: changes)
    }

    static func load(_ load: LoadStore, _ strain: StrainStore, _ awake: AwakeKeeper, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("load"), name: "Mac", changes: changes,
            run: {
                async let minute: Void = load.follow()
                async let waking: Void = awake.follow()
                await strain.follow()
                _ = await (minute, waking)
            },
            glance: { strain.shown.map(Glance.init) }, happenings: { strain.shown.map { [Happening($0)] } ?? [] },
            section: ModuleSection(tiles: { [.load(load, strain, awake)] }) { _ in LoadPage(store: load, strain: strain, awake: awake) }
        )
    }
}

extension ModuleTile {
    static func load(_ load: LoadStore, _ strain: StrainStore, _ awake: AwakeKeeper) -> ModuleTile {
        ModuleTile(
            id: "load", width: .half, tint: strain.shown?.tint ?? Tint(Palette.cyan, Palette.blue), opensPage: true,
            label: { (load.sample ?? .expected).spoken(strain: strain.shown, isAwake: awake.state.isHeld) }
        ) { _ in LoadTile(store: load, strain: strain, awake: awake) }
    }
}
