import AVFoundation
import VoiceTalk

/// Through what the Mac is heard with now. The engine is made for one sentence and stopped after it, so nothing holds the device in between.
final class Speaker: SoundPlayer {
    /// Calls back when another device is chosen, for as long as what it gives is kept.
    typealias Watch = @Sendable (_ act: @escaping @Sendable () -> Void) -> AnyObject

    /// Beyond the time of the sound itself. A device that takes nothing would keep us for ever.
    private static let patience = 3.0

    private let queue = DispatchQueue(label: "notch-voice.speaker", qos: .userInitiated)
    private let watch: Watch

    init(watch: @escaping Watch = OutputDevice.whenChanged) { self.watch = watch }

    func play(_ sound: Sound) async throws(VoiceFault) {
        guard let device = OutputDevice() else { throw .output }
        let lead = device.isSlowToWake ? 0.25 : 0
        let engine = AVAudioEngine()
        let tail = engine.outputNode.presentationLatency + 0.05
        let tape = Tape(sound, lead: Int(lead * Double(Sound.rate)), tail: Int(tail * Double(Sound.rate)))
        let end = PlayEnd()
        let isHeard = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async { [watch] in continuation.resume(returning: Self.run(engine, tape, end, watch, within: lead + sound.seconds + tail + Self.patience)) }
            }
        } onCancel: {
            tape.letGo()
        }
        guard isHeard else { throw .output }
    }

    /// Whether it was played to its end, or to that of its fade.
    private static func run(_ engine: AVAudioEngine, _ tape: Tape, _ end: PlayEnd, _ watch: Watch, within limit: Double) -> Bool {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(Sound.rate), channels: 1) else { return false }
        let source = AVAudioSourceNode(format: format) { _, _, count, buffers in
            guard let start = UnsafeMutableAudioBufferListPointer(buffers).first?.mData else { return noErr }
            if tape.read(into: UnsafeMutableBufferPointer(start: start.assumingMemoryBound(to: Float.self), count: Int(count))) { end.tell(true) }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        // The engine stops by itself when the device changes its format, and goes on with another device when one is chosen. Both end the sentence:
        // what was meant for headphones is not for the room.
        let news = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { _ in end.tell(false) }
        let change = watch { end.tell(false) }
        defer {
            NotificationCenter.default.removeObserver(news)
            withExtendedLifetime(change) {}
            engine.stop()
        }
        guard (try? engine.start()) != nil else { return false }
        return end.wait(limit)
    }
}
