import CryptoKit
import Foundation
import Synchronization

/// Gets one file from one address, piece by piece into a file beside its place. It stands in its place only when all of it is right.
struct ModelDownload: Sendable {
    let file: ModelFile
    /// Of the file itself.
    let address: URL
    let place: URL
    let settings: URLSessionConfiguration

    init(_ file: ModelFile, from address: URL, to place: URL, settings: URLSessionConfiguration = .ephemeral) {
        self.file = file
        self.address = address
        self.place = place
        // It tells the place nothing but what any request does, and keeps nothing of it.
        settings.httpShouldSetCookies = false
        settings.urlCache = nil
        settings.timeoutIntervalForRequest = 30 // without a byte
        self.settings = settings
    }

    /// Cancelling the task breaks it off. Whatever comes of it, nothing is left beside the place.
    func run(progress: @escaping @Sendable (_ percent: Int) -> Void) async throws(ModelFault) {
        let part = place.appendingPathExtension("\(UUID().uuidString).part")
        defer { try? FileManager.default.removeItem(at: part) }
        guard FileManager.default.createFile(atPath: part.path(percentEncoded: false), contents: nil, attributes: [.posixPermissions: 0o600]),
              let writer = try? FileHandle(forWritingTo: part) else { throw .disk }
        let arrival = Arrival(file, into: writer, progress: progress)
        let session = URLSession(configuration: settings, delegate: arrival, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: address)
        let fault = await withTaskCancellationHandler { await arrival.end(of: task) } onCancel: { task.cancel() }
        if let fault { throw fault }
        // In one step, over whatever stands there.
        guard rename(part.path(percentEncoded: false), place.path(percentEncoded: false)) == 0 else { throw .disk }
    }
}

/// Takes the pieces as they come. All of it is called on the one queue of its session.
private final class Arrival: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let file: ModelFile
    private let writer: FileHandle
    private let progress: @Sendable (Int) -> Void
    private var sum = SHA256()
    private var count = 0
    private var percent = 0
    private var fault: ModelFault?
    private let ending = Ending()

    init(_ file: ModelFile, into writer: FileHandle, progress: @escaping @Sendable (Int) -> Void) {
        self.file = file
        self.writer = writer
        self.progress = progress
    }

    func end(of task: URLSessionDataTask) async -> ModelFault? {
        task.resume()
        return await ending.fault()
    }

    /// The file is at the address we know, or nowhere.
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest) async -> URLRequest? { nil }

    func urlSession(_: URLSession, dataTask _: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return refuse(.unreachable) }
        // -1 when it does not say.
        guard [-1, Int64(file.size)].contains(response.expectedContentLength) else { return refuse(.damaged) }
        return .allow
    }

    func urlSession(_: URLSession, dataTask task: URLSessionDataTask, didReceive piece: Data) {
        guard fault == nil else { return }
        count += piece.count
        if count > file.size { fault = .damaged } else if (try? writer.write(contentsOf: piece)) == nil { fault = .disk }
        guard fault == nil else { return task.cancel() }
        sum.update(data: piece)
        let reached = count * 100 / file.size
        if reached > percent {
            percent = reached
            progress(reached)
        }
    }

    func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError error: (any Error)?) {
        if fault == nil, error != nil { fault = .unreachable }
        if fault == nil, (try? writer.close()) == nil { fault = .disk }
        if fault == nil, count != file.size || sum.finalize().text != file.digest { fault = .damaged }
        ending.tell(fault)
    }

    private func refuse(_ why: ModelFault) -> URLSession.ResponseDisposition {
        fault = why
        return .cancel
    }
}

/// What became of it, told once. One that is cancelled before it has begun may be over before anybody waits for that.
final class Ending: Sendable {
    private enum State {
        case open
        case awaited(CheckedContinuation<ModelFault?, Never>)
        case over(ModelFault?)
    }

    private let state = Mutex(State.open)

    func tell(_ fault: ModelFault?) {
        let waiting = state.withLock { state in
            defer { state = .over(fault) }
            if case .awaited(let waiting) = state { return Optional(waiting) }
            return nil
        }
        waiting?.resume(returning: fault)
    }

    /// For one who asks.
    func fault() async -> ModelFault? {
        await withCheckedContinuation { waiting in
            let told: ModelFault?? = state.withLock { state in
                if case .over(let fault) = state { return .some(fault) }
                state = .awaited(waiting)
                return .none
            }
            if let told { waiting.resume(returning: told) }
        }
    }
}

extension SHA256Digest {
    var text: String { map { String(format: "%02x", $0) }.joined() }
}
