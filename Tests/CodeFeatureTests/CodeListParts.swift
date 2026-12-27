import CodeHosts

extension CodeList {
    /// What asks something of the user, and the others.
    var front: [CodeRow] { rows.filter { $0.state.kind != .rest } }
    var rest: [CodeRow] { rows.filter { $0.state.kind == .rest } }
}
