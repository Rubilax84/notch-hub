import Foundation

/// The window server's own library. Its functions are private and may be gone after an update of macOS, so each is looked up at run time.
struct SkyLight {
    static let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

    private let handle: UnsafeMutableRawPointer

    init?(path: String = SkyLight.path) {
        guard let handle = dlopen(path, RTLD_LAZY) else { return nil }
        self.handle = handle
    }

    func find<F>(_ name: String, as type: F.Type) -> F? { dlsym(handle, name).map { unsafeBitCast($0, to: type) } }
}
