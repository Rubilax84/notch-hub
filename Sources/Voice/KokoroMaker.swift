import Foundation
import VoiceTalk

/// Makes the sound of a sentence. Cancelling the task ends it, if need be in the middle.
protocol SoundMaker: Sendable {
    func sound(of text: String) async throws(VoiceFault) -> Sound
}

/// Kokoro's voice `af_heart`. All it works with is loaded with the first sentence and stays until the program ends.
final class KokoroMaker: SoundMaker, @unchecked Sendable {
    /// Longer than this nobody is told anything.
    static let longest = 30.0

    private struct Tools {
        let pronunciation: Pronunciation
        let style: VoiceStyle
        let model: SpeechModel
    }

    private let parts: Parts
    private let model: URL, digest: String
    private let queue = DispatchQueue(label: "notch-voice.making", qos: .userInitiated)
    /// Confined to `queue`.
    private var tools: Tools?

    init(model: URL, digest: String, parts: Parts = .own()) {
        self.model = model
        self.digest = digest
        self.parts = parts
    }

    func sound(of text: String) async throws(VoiceFault) -> Sound {
        let stopper = Stopper()
        let made = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async { continuation.resume(returning: self.make(text, until: stopper)) }
            }
        } onCancel: {
            stopper.stop()
        }
        return try made.get()
    }

    private func make(_ text: String, until stopper: Stopper) -> Result<Sound, VoiceFault> {
        // Whoever has called off what stood in line need not wait for a model to be loaded.
        guard !stopper.isStopped else { return .failure(.engine) }
        guard SpokenText.isFit(text) else { return .failure(.text) }
        do throws(VoiceFault) {
            let tools = try loaded()
            let tokens = Tokens.of(tools.pronunciation.sounds(of: text))
            guard !tokens.isEmpty, tokens.count <= Tokens.most else { throw .text }
            // The model was trained with a 0 at both ends.
            guard let sound = try? tools.model.sound(of: [0] + tokens + [0], style: tools.style.row(for: tokens.count), until: stopper) else { throw .engine }
            guard sound.seconds <= Self.longest else { throw .text }
            return .success(sound.trimmed().levelled())
        } catch {
            return .failure(error)
        }
    }

    private func loaded() throws(VoiceFault) -> Tools {
        if let tools { return tools }
        guard let file = MappedFile(model) else { throw .modelMissing }
        guard file.digest == digest else { throw .modelDamaged }
        guard let pronunciation = try? Pronunciation(Library(parts.pronouncing), data: parts.data),
              let style = (try? Data(contentsOf: parts.style)).flatMap(VoiceStyle.init),
              let model = try? SpeechModel(parts.runtime, file.bytes) else { throw .engine }
        let tools = Tools(pronunciation: pronunciation, style: style, model: model)
        self.tools = tools
        return tools
    }
}

enum SpokenText {
    /// In Unicode scalars: one letter may have marks on it without end.
    static let longest = 300

    /// Whether it can be a sentence at all. What it says is for the hub to decide.
    static func isFit(_ text: String) -> Bool {
        let signs = text.unicodeScalars
        return signs.count <= longest && signs.contains { !$0.properties.isWhitespace }
            && !signs.contains { [.control, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) }
    }
}
