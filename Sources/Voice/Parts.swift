import Darwin
import Foundation

/// Where the libraries and the data lie in the app, seen from this program: Contents/Helpers/notch-voice.
struct Parts {
    let runtime: URL, pronouncing: URL
    /// Holds `espeak-ng-data`.
    let data: URL
    let style: URL

    /// `contents` is the folder Contents of the app.
    init(in contents: URL) {
        runtime = contents.appending(path: "Frameworks/libonnxruntime.dylib")
        pronouncing = contents.appending(path: "Frameworks/libespeak-ng.dylib")
        data = contents.appending(path: "Resources/voice")
        style = data.appending(path: "af_heart.style")
    }

    /// The place of the program itself, and not what its command line or `Bundle` say.
    static func own() -> Parts {
        var size: UInt32 = 0
        _ = _NSGetExecutablePath(nil, &size)
        let path = String(unsafeUninitializedCapacity: Int(size)) { room in
            room.withMemoryRebound(to: CChar.self) { _NSGetExecutablePath($0.baseAddress, &size) == 0 ? strlen($0.baseAddress!) : 0 }
        }
        return Parts(in: URL(filePath: path).resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent())
    }
}
