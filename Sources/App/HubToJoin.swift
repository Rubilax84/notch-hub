import NotchShell

/// The hub as whoever tells of it in another way than by light needs it.
@MainActor
protocol HubToJoin: AnyObject {
    func join(_ listener: any HubAudience)
    func leave(_ listener: any HubAudience)
}
