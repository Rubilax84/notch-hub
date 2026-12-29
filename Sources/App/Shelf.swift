import Foundation

/// Where build-app.sh puts what other programs are given: the plugins, the helper for envai and those for servers.
struct Shelf {
    let folder: URL

    /// Inside of an app to give away, so that an update brings all of it. Beside one that was built here: without a certificate
    /// the helpers name the very app they belong to, and it could not hold them.
    init(of app: Bundle = .main) {
        let inside = app.resourceURL
        let isInside = inside.map { FileManager.default.fileExists(atPath: $0.appending(path: ".claude-plugin").path) } ?? false
        folder = isInside ? inside! : app.bundleURL.deletingLastPathComponent()
    }

    /// Whether another program may be told of this place. A disk image goes away, and macOS runs an app that was not yet moved out of
    /// the downloads from a place it makes up; both can only be read.
    /// Asked of the system itself: Foundation says of no volume that it can only be read (macOS 27.3).
    var stays: Bool {
        var volume = statfs()
        return statfs(folder.path(percentEncoded: false), &volume) == 0 && volume.f_flags & UInt32(MNT_RDONLY) == 0
    }
}
