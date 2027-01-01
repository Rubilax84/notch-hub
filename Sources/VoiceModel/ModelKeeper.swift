import CryptoKit
import Foundation

/// Keeps the model in a folder of its own, in which there is nothing else.
public actor ModelKeeper: ModelKeeping {
    /// Where the model lies once it is there.
    public nonisolated let place: URL

    private let file: ModelFile
    private let address: URL?
    private let settings: URLSessionConfiguration
    private var state: ModelState
    private var watchers: [UUID: AsyncStream<ModelState>.Continuation] = [:]
    private var fetching: Task<Void, Never>?

    /// `source` is the folder on a server where the models lie; without one nothing can be fetched.
    public init(_ file: ModelFile = .kokoro, in folder: URL = .voiceModels, from source: URL? = .voiceSource()) {
        self.init(file, in: folder, from: source, settings: .ephemeral)
    }

    init(_ file: ModelFile, in folder: URL, from source: URL?, settings: URLSessionConfiguration) {
        self.file = file
        self.settings = settings
        place = folder.appending(path: file.name, directoryHint: .notDirectory)
        address = source?.appending(path: file.name, directoryHint: .notDirectory)
        // By its size alone: whoever speaks with it reads all of it before.
        let isThere = (try? FileManager.default.attributesOfItem(atPath: place.path(percentEncoded: false))[.size] as? Int) == file.size
        state = isThere ? .ready : .absent(canFetch: source != nil)
    }

    public func states() -> AsyncStream<ModelState> {
        let (states, watcher) = AsyncStream.makeStream(of: ModelState.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        watcher.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        watchers[id] = watcher
        watcher.yield(state)
        return states
    }

    public func fetch() async {
        if fetching == nil, state != .ready, let address {
            state(.fetching(percent: 0))
            fetching = Task { await get(from: address) }
        }
        await fetching?.value
    }

    public func cancel() async {
        fetching?.cancel()
        await fetching?.value
    }

    public func remove() async {
        await cancel()
        try? FileManager.default.removeItem(at: folder)
        state(absent)
    }

    public func check() async {
        guard fetching == nil else { return }
        let isRight = await Self.isRight(place, file)
        // Somebody may have begun to fetch it meanwhile, or have taken it away.
        guard fetching == nil else { return }
        guard FileManager.default.fileExists(atPath: place.path(percentEncoded: false)) else { return state(absent) }
        state(isRight.map { $0 ? .ready : .broken(.damaged) } ?? absent)
    }

    private var folder: URL { place.deletingLastPathComponent() }
    private var absent: ModelState { .absent(canFetch: address != nil) }

    private func get(from address: URL) async {
        do throws(ModelFault) {
            // What an app that ended in the middle has left goes, and so does an earlier model.
            try? FileManager.default.removeItem(at: folder)
            guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil
            else { throw .disk }
            try await ModelDownload(file, from: address, to: place, settings: settings).run { percent in Task { await self.hasCome(percent) } }
            end(.ready)
        } catch {
            rmdir(folder.path(percentEncoded: false)) // only when it is empty: another copy of the app may be at it
            end(Task.isCancelled ? absent : .broken(error))
        }
    }

    /// The pieces may be told of in another order than they came in, and the last of them when all is over.
    func hasCome(_ percent: Int) {
        guard case .fetching(let before) = state, percent > before else { return }
        state(.fetching(percent: percent))
    }

    private func end(_ state: ModelState) {
        fetching = nil
        self.state(state)
    }

    private func state(_ new: ModelState) {
        guard new != state else { return }
        state = new
        watchers.values.forEach { $0.yield(new) }
    }

    private func forget(_ id: UUID) { watchers[id] = nil }

    /// `nil` when there is no such file.
    @concurrent private static func isRight(_ place: URL, _ file: ModelFile) async -> Bool? {
        guard let bytes = try? Data(contentsOf: place, options: .alwaysMapped) else { return nil }
        return bytes.count == file.size && SHA256.hash(data: bytes).text == file.digest
    }
}

extension URL {
    /// In the hub's own folder.
    public static var voiceModels: URL { applicationSupportDirectory.appending(path: "NotchHub/voice", directoryHint: .isDirectory) }

    /// The place build-app.sh has written into the app, if it has. Nothing but https counts.
    public static func voiceSource(of app: Bundle = .main) -> URL? { voiceSource(named: app.object(forInfoDictionaryKey: "NotchVoiceSource") as? String) }

    static func voiceSource(named text: String?) -> URL? {
        guard let source = text.flatMap({ URL(string: $0) }), source.scheme == "https", source.host() != nil else { return nil }
        return source
    }
}
