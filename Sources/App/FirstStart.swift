import Transport

/// Whether the hub is here for the first time. Then the settings open by themselves: on a Mac without a notch nothing at all would be seen
/// of it, and nobody would know that it runs.
@MainActor
struct FirstStart {
    let isNow: Bool

    /// Asked before anything is made or saved. Every version so far has made that folder at its start, so whoever comes from an earlier one is
    /// not here for the first time, though they never changed a setting.
    init(_ preferences: Preferences, _ folder: SocketFolder) { isNow = preferences.isUntouched && !folder.isThere }
}
