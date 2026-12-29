import CodeHosts

extension CodeList {
    /// What asks something of the user, and the others.
    var front: [CodeRow] { rows.filter { $0.kind != .rest } }
    var rest: [CodeRow] { rows.filter { $0.kind == .rest } }
}
