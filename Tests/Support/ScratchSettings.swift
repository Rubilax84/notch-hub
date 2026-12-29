import Foundation

/// Settings of a test's own, gone with the test. They lie in a folder of the test and not in ~/Library/Preferences: there macOS writes an
/// empty file anew for each name that was ever used, also after all in it was removed.
public final class ScratchSettings {
    public let defaults: UserDefaults
    private let folder: ScratchFolder
    public var file: URL { folder.file("settings.plist") }

    public init() throws {
        folder = try ScratchFolder()
        defaults = UserDefaults(suiteName: folder.file("settings").path(percentEncoded: false))! // `nil` only for the name of the app itself
    }
}
