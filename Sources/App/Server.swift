import RemoteHosts

/// Another computer that the user has added.
struct Server: Codable, Equatable, Identifiable {
    let host: RemoteHost
    var isOn = true
    var id: RemoteHost { host }
}
