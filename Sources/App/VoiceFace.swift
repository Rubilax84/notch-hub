import Announcing
import Speech
import VoiceModel

/// How it stands with the voice, in one line, and what can be done about it.
struct VoiceFace: Equatable {
    enum Action: String { case fetch = "Download", fetchAgain = "Download Again", tryAgain = "Try Again", unmute = "Unmute" }

    let words: String
    let light: ConnectionLight
    var action: Action?

    private init(_ words: String, _ light: ConnectionLight, _ action: Action? = nil) { (self.words, self.light, self.action) = (words, light, action) }

    /// Of a voice that is on. `nil` while that is not known yet.
    init?(_ model: ModelState?, _ trouble: SpeechFailure?, _ silence: Quiet.Reason?) {
        switch model {
        case nil: return nil
        case .absent(canFetch: true): self.init("The voice has to be downloaded once, 164 MB.", .attention, .fetch)
        case .absent(canFetch: false): self.init("The voice is missing, and this copy of Notch Hub cannot download it.", .broken)
        case .fetching(let percent): self.init("Downloading the voice, \(percent)%", .underWay)
        case .broken(.unreachable): self.init("The voice could not be downloaded. Check your connection.", .broken, .tryAgain)
        case .broken(.disk): self.init("The voice could not be saved. Your disk may be full.", .broken, .tryAgain)
        case .broken(.damaged): self.init("The voice on this Mac is damaged.", .broken, .fetchAgain)
        case .ready: self.init(trouble, silence)
        }
    }

    private init(_ trouble: SpeechFailure?, _ silence: Quiet.Reason?) {
        switch trouble {
        case .unusable: self.init("The voice has stopped working.", .broken, .tryAgain)
        case .model: self.init("The voice on this Mac cannot be used.", .broken, .tryAgain)
        case .output: self.init("The last sentence had nothing to be heard through.", .attention)
        case .breakdown: self.init("The last sentence could not be said.", .attention)
        case nil, .cancelled, .busy, .text, .gone: self = silence.map { Self($0) } ?? Self("Ready to speak.", .good)
        }
    }

    private init(_ silence: Quiet.Reason) {
        switch silence {
        case .muted: self.init("Muted in the menu of the hub.", .off, .unmute)
        case .looking: self.init("Silent while you have the hub open.", .off)
        case .locked: self.init("Silent while the screen is locked.", .off)
        case .away: self.init("Silent while another user is on the screen.", .off)
        case .asleep: self.init("Silent for a moment after your Mac wakes.", .off)
        case .call: self.init("Silent while another app uses the microphone.", .off)
        case .voiceOver: self.init("Silent while VoiceOver is on.", .off)
        case .noSound: self.init("Silent while the sound of your Mac is off.", .off)
        }
    }
}
