import Foundation
import MacQuiet
import NotchShell
import VoiceModel
import VoiceProgram

extension VoiceDesk {
    /// `nil` in an app that was built without the voice: then nothing says a word of it.
    convenience init?(_ choices: VoiceChoices, in app: Bundle = .main) {
        let program = app.bundleURL.appending(path: "Contents/Helpers/notch-voice", directoryHint: .notDirectory)
        guard FileManager.default.isExecutableFile(atPath: program.path(percentEncoded: false)) else { return nil }
        let file = ModelFile.kokoro, keeper = ModelKeeper(file)
        self.init(choices, VoiceProgram(program, model: keeper.place, digest: file.digest), keeper, VoiceRoom(choices, MacQuiet()))
    }

    /// In the menu of the hub, while there is a voice to be muted.
    var commands: [MenuCommand] {
        [
            MenuCommand("Mute Voice", staysOpen: true, isThere: { self.isSpeaking && !self.choices.isMuted }) { self.mute(true) },
            MenuCommand("Unmute Voice", staysOpen: true, isThere: { self.isSpeaking && self.choices.isMuted }) { self.mute(false) },
        ]
    }
}
