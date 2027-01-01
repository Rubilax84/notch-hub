import Darwin
import Foundation

/// A library that lies in the app. It is opened when it is needed, so the package builds and its tests run on a Mac without it.
struct Library {
    struct Missing: Error {}

    private let handle: UnsafeMutableRawPointer

    /// By its full path, so that no other of the same name is taken. It stays open until the program ends.
    init(_ file: URL) throws(Missing) {
        guard let handle = dlopen(file.path(percentEncoded: false), RTLD_NOW | RTLD_LOCAL) else { throw Missing() }
        self.handle = handle
    }

    /// `Function` has to be what the header of the library says of it.
    func function<Function>(_ name: String, as _: Function.Type) throws(Missing) -> Function {
        guard let place = dlsym(handle, name) else { throw Missing() }
        return unsafeBitCast(place, to: Function.self)
    }
}
