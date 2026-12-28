import ActivitiesFeature
import ClientGateway
import HubKit
import Transport

extension HubModule {
    static func programs(_ clients: KnownClients) -> HubModule {
        let changes = ModuleChanges()
        let store = ActivityStore(door: SocketDoor(in: .clients), choices: clients) { changes.tell() }
        clients.onChange = { [weak store] in store?.choicesChanged() }
        return .activities(store, changes: changes)
    }
}
