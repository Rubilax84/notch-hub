import Foundation

/// Speech as the model makes it: one channel, each sample between -1 and 1.
struct Sound: Equatable, Sendable {
    static let rate = 24_000
    private static let peak: Float = 0.8

    var samples: [Float]

    var seconds: Double { Double(samples.count) / Double(Self.rate) }

    /// Without the silence at both ends. Measured as kokoro_onnx does, which has it from librosa: in frames of 2048 samples, one every 512,
    /// of which those more than 60 dB below the loudest are silence.
    func trimmed() -> Sound {
        let frame = 2048, step = 512
        var sums = [0.0] // of the squares up to each sample
        sums.reserveCapacity(samples.count + 1)
        for sample in samples { sums.append(sums.last! + Double(sample) * Double(sample)) }
        let power = (0...samples.count / step).map { index in
            let from = max(index * step - frame / 2, 0), to = min(index * step + frame / 2, samples.count)
            return max((sums[to] - sums[from]) / Double(frame), 1e-10)
        }
        let least = power.max()! * 1e-6
        guard let first = power.firstIndex(where: { $0 > least }), let last = power.lastIndex(where: { $0 > least }) else { return self }
        return Sound(samples: Array(samples[min(first * step, samples.count)..<min((last + 1) * step, samples.count)]))
    }

    /// As loud as every other one.
    func levelled() -> Sound {
        let loudest = samples.reduce(0) { max($0, abs($1)) }
        return Sound(samples: samples.map { $0 / max(loudest, 1e-6) * Self.peak })
    }
}
