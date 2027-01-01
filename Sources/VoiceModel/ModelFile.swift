import Foundation

/// A file that is one of a kind: whatever differs in a byte is not it. Another model has another name.
public struct ModelFile: Equatable, Sendable {
    public let name: String
    public let size: Int
    /// SHA-256.
    public let digest: String

    public init(name: String, size: Int, digest: String) { (self.name, self.size, self.digest) = (name, size, digest) }

    /// Made by scripts/make-voice-model.py, which holds its result against the same number.
    public static let kokoro = ModelFile(
        name: "kokoro-v1.0-half.onnx", size: 163_500_798, digest: "70857d9646498bd2886f6cd055bf08c3be001ce8b2af59f073f77b6692f2a34c"
    )
}
