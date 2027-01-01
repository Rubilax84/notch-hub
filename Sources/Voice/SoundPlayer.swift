import Foundation
import VoiceTalk

/// Lets a sound be heard, and comes back when it is over. When the task is cancelled it fades at once, and that is no error.
protocol SoundPlayer: Sendable {
    func play(_ sound: Sound) async throws(VoiceFault)
}

/// Takes the time of the sound and makes none, for tests and for measuring.
struct SilentPlayer: SoundPlayer {
    func play(_ sound: Sound) async throws(VoiceFault) { try? await Task.sleep(for: .seconds(sound.seconds)) }
}
