import RemoteHosts

/// Another computer that the user has added.
struct Server: Codable, Equatable, Identifiable {
    let host: RemoteHost
    var isOn = true
    /// Something of ours may be on it. Only where that is certain it is not so: whoever removes the server is told what stays there.
    var mayHoldOurs = true
    var id: RemoteHost { host }
}

extension Server {
    /// Up to version 0.5.1 nothing was said of what may be there.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        host = try values.decode(RemoteHost.self, forKey: .host)
        isOn = try values.decode(Bool.self, forKey: .isOn)
        mayHoldOurs = try values.decodeIfPresent(Bool.self, forKey: .mayHoldOurs) ?? true
    }
}
