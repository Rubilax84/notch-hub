@testable import HubKit
import HubStyle
import NotchShell
import Testing
import TestSupport
@testable import UpdateFeature

@MainActor
private final class Updates: Updater {
    var looksByItself = true
    var tell: (String?) -> Void = { _ in }
    var checks = 0
    func start(tell: @escaping @MainActor (String?) -> Void) { self.tell = tell }
    func check() { checks += 1 }
}

@MainActor
struct UpdateTests {
    private let updates = Updates()

    @Test func theHubNamesAVersionWhileItWaits() {
        let store = UpdateStore(updates), module = HubModule.update(store)
        store.start()
        #expect(module.glance() == nil && module.section?.tiles().isEmpty == true && ModuleContract.breaches(of: module).isEmpty)
        updates.tell("0.3.0")
        #expect(module.glance()?.words == "Version 0.3.0" && module.section?.tiles().count == 1 && ModuleContract.breaches(of: module).isEmpty)
        updates.tell(nil)
        #expect(module.glance() == nil && module.section?.tiles().isEmpty == true)
    }

    @Test func theClosedNotchNamesEachVersionUntilTheHubWasOpen() {
        let store = UpdateStore(updates), module = HubModule.update(store)
        store.start()
        updates.tell("0.3.0")
        module.section?.seen()
        #expect(module.glance() == nil && module.section?.tiles().count == 1)
        updates.tell("0.4.0")
        #expect(module.glance()?.words == "Version 0.4.0" && module.happenings() == [Happening("0.4.0", .news, Palette.blue, spoken: .update)])
    }

    @Test func aClickOnTheWordsBringsUpTheWindowOfTheUpdate() throws {
        let store = UpdateStore(updates), module = HubModule.update(store)
        store.start()
        #expect(module.happenings().isEmpty && !module.openNote("0.3.0"))
        updates.tell("0.3.0")
        let note = try #require(module.glance()?.note)
        #expect(note.title == "Version 0.3.0" && note.state == "Ready" && !module.openNote("0.2.0") && updates.checks == 0)
        #expect(module.openNote(note.id) && updates.checks == 1)
        module.section?.seen()
        #expect(module.happenings().isEmpty && !module.openNote(note.id))
    }

    /// "Leave me alone" counts at once and not only for the next version.
    @Test func turnedOffTheHubDoesNotNameItAndTheSettingsDo() async {
        let store = UpdateStore(updates), module = HubModule.update(store)
        var tells = 0
        module.changes.listener = { tells += 1 }
        store.start()
        updates.tell("0.3.0")
        let running = Task { await module.run() }
        #expect(await eventually { tells == 1 })
        store.looksByItself = false
        #expect(await eventually { tells == 2 })
        #expect(module.glance() == nil && module.section?.tiles().isEmpty == true && store.waiting == "0.3.0")
        module.section?.seen()
        store.looksByItself = true
        #expect(module.glance() != nil && module.section?.tiles().count == 1, "it was not seen there meanwhile")
        running.cancel()
        await running.value
    }

    @Test func theHubIsToldOfAChange() async {
        let store = UpdateStore(updates), module = HubModule.update(store)
        var tells = 0
        module.changes.listener = { tells += 1 }
        store.start()
        let running = Task { await module.run() }
        #expect(await eventually { tells == 1 })
        updates.tell("0.3.0")
        #expect(await eventually { tells == 2 })
        running.cancel()
        await running.value
    }

    @Test func aClickAndTheSwitchReachTheUpdater() {
        updates.looksByItself = true
        let store = UpdateStore(updates)
        #expect(store.looksByItself)
        store.looksByItself = false
        store.check()
        #expect(!updates.looksByItself && updates.checks == 1)
    }
}
