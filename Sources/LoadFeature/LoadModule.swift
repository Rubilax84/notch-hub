import HubKit
import HubStyle
import KeepAwake
import LoadCore
import NotchShell
import Observation

extension HubModule {
    /// How hard the Mac works, and who is to blame; and whether it may fall asleep.
    ///
    /// `source` is asked only while the tile or the page is on the screen, `uses` and `strains` all the time. `awake` holds nothing once
    /// the module has ended. `glows` tells whether the closed notch is to glow while the Mac works hard.
    public static func load(from source: some LoadSource, uses: some UseSource, strains: some StrainSource, awake: AwakeKeeper, glows: @escaping @MainActor @Sendable () -> Bool) -> HubModule {
        let changes = ModuleChanges(), work = WorkLevel { changes.tell() }
        return load(LoadStore(source, uses: uses, onUse: work.take), StrainStore(strains) { changes.tell() }, CulpritFinder(source), work, awake, glows: glows, changes: changes)
    }

    static func load(_ load: LoadStore, _ strain: StrainStore, _ culprits: CulpritFinder, _ work: WorkLevel, _ awake: AwakeKeeper, glows: @escaping @MainActor @Sendable () -> Bool, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("load"), name: "Mac", changes: changes,
            run: {
                async let minute: Void = load.follow()
                async let waking: Void = awake.follow()
                async let _: Void = changes.tell(whenever: glows) // ends with the rest: a choice has no end of its own
                await strain.follow()
                _ = await (minute, waking)
            },
            glance: { strain.shown.map(Glance.init) }, happenings: { strain.shown.map { [Happening($0, spoken: $0.spoken(with: culprits))] } ?? [] },
            glow: { glows() ? max(work.level, strain.shown?.level ?? .usual).glow : nil },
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

private extension ModuleChanges {
    /// The switch in the settings holds at once.
    func tell(whenever choice: @escaping @MainActor @Sendable () -> Bool) async {
        for await _ in Observations({ choice() }) { tell() }
    }
}
