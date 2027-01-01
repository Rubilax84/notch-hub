import COnnxRuntime
import Foundation

/// The network that makes sound of tokens, run by ONNX Runtime. Used by one thread at a time.
final class SpeechModel {
    struct Broken: Error {}

    private static let threads: Int32 = 4
    private static let speed: [Float] = [1]

    private let api: OrtApi
    private var environment: OpaquePointer?, session: OpaquePointer?, memory: OpaquePointer?

    /// Takes what it needs out of `bytes`; they may go afterwards.
    init(_ file: URL, _ bytes: UnsafeRawBufferPointer) throws {
        // The library is built to tell Microsoft of its use. It looks at this once, so it is said before the library is opened. `Confinement`
        // would stop it as well.
        setenv("ORT_DISABLE_TELEMETRY", "1", 1)
        let library = try Library(file)
        typealias Base = @convention(c) () -> UnsafePointer<OrtApiBase>?
        guard let api = try library.function("OrtGetApiBase", as: Base.self)()?.pointee.GetApi(UInt32(ORT_API_VERSION)) else { throw Broken() }
        self.api = api.pointee
        try check(self.api.CreateEnv(Int32(ORT_LOGGING_LEVEL_FATAL), "notch-voice", &environment))
        try check(self.api.DisableTelemetryEvents(environment))
        try check(self.api.CreateCpuMemoryInfo(Int32(OrtDeviceAllocator), Int32(OrtMemTypeDefault), &memory))
        var options: OpaquePointer?
        try check(self.api.CreateSessionOptions(&options))
        defer { self.api.ReleaseSessionOptions(options) }
        try check(self.api.SetIntraOpNumThreads(options, Self.threads))
        // Its threads rest while they wait: a sentence takes no longer, and the processor is left to others.
        try check(self.api.AddSessionConfigEntry(options, "session.intra_op.allow_spinning", "0"))
        // Else one of them lays out the weights for the processor, and the others look on.
        try check(self.api.AddSessionConfigEntry(options, "session.prepack.enable_parallel", "1"))
        try check(self.api.CreateSessionFromArray(environment, bytes.baseAddress, bytes.count, options, &session))
    }

    deinit {
        api.ReleaseSession(session)
        api.ReleaseMemoryInfo(memory)
        api.ReleaseEnv(environment)
    }

    /// `style` is how the voice speaks a text of this length. Ends early, with an error, when `stopper` says so.
    func sound(of tokens: [Int64], style: [Float], until stopper: Stopper) throws -> Sound {
        var inputs: [OpaquePointer?] = [], options: OpaquePointer?, output: OpaquePointer?
        defer {
            inputs.forEach { api.ReleaseValue($0) }
            api.ReleaseValue(output)
            api.ReleaseRunOptions(options)
        }
        try check(api.CreateRunOptions(&options))
        return try tokens.withUnsafeBufferPointer { tokens in
            try style.withUnsafeBufferPointer { style in
                try Self.speed.withUnsafeBufferPointer { speed in
                    inputs.append(try tensor(tokens, [1, Int64(tokens.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64))
                    inputs.append(try tensor(style, [1, Int64(style.count)], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT))
                    inputs.append(try tensor(speed, [1], ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT))
                    try run(inputs, &output, options, until: stopper)
                }
            }
            return try sound(in: output)
        }
    }

    private func run(_ inputs: [OpaquePointer?], _ output: inout OpaquePointer?, _ options: OpaquePointer?, until stopper: Stopper) throws {
        nonisolated(unsafe) let handle = options // the library lets any thread say this much to it
        let terminate = api.RunOptionsSetTerminate!, release = api.ReleaseStatus!
        let status = ["tokens", "style", "speed"].withCStrings { names in
            ["audio"].withCStrings { outputs in
                stopper.during({ api.Run(session, options, names, inputs, inputs.count, outputs, 1, &output) }, end: { release(terminate(handle)) })
            }
        }
        guard let status else { throw Broken() }
        try check(status)
    }

    private func sound(in output: OpaquePointer?) throws -> Sound {
        var info: OpaquePointer?, kind: Int32 = 0, count = 0, data: UnsafeMutableRawPointer?
        try check(api.GetTensorTypeAndShape(output, &info))
        defer { api.ReleaseTensorTypeAndShapeInfo(info) }
        try check(api.GetTensorElementType(info, &kind))
        try check(api.GetTensorShapeElementCount(info, &count))
        try check(api.GetTensorMutableData(output, &data))
        guard kind == ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, let data else { throw Broken() }
        return Sound(samples: Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count)))
    }

    /// The library reads `values` where they are, and does not write to them.
    private func tensor<Value>(_ values: UnsafeBufferPointer<Value>, _ shape: [Int64], _ kind: Int) throws -> OpaquePointer? {
        var tensor: OpaquePointer?
        let start = UnsafeMutableRawPointer(mutating: values.baseAddress)
        try check(api.CreateTensorWithDataAsOrtValue(memory, start, values.count * MemoryLayout<Value>.stride, shape, shape.count, Int32(kind), &tensor))
        return tensor
    }

    /// What the library complains of is not passed on.
    private func check(_ status: OpaquePointer?) throws {
        guard let status else { return }
        api.ReleaseStatus(status)
        throw Broken()
    }
}

private extension [String] {
    func withCStrings<Result>(_ body: (UnsafePointer<UnsafePointer<CChar>?>) throws -> Result) rethrows -> Result {
        let copies = map { strdup($0) }
        defer { copies.forEach { free($0) } }
        return try body(copies.map { UnsafePointer($0) })
    }
}
