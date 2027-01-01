import Foundation
@testable import PhoneRelay
import Testing
import TestSupport

struct LinkFileTests {
    private let scratch: ScratchFolder, folder: URL, file: LinkFile
    private let link = KeptLink(secret: PhoneSecret(String(repeating: "s", count: 43))!, name: "Anna")
    private var place: URL { folder.appending(path: "link.json") }

    init() throws {
        scratch = try ScratchFolder()
        folder = scratch.file("NotchHub/phone")
        file = LinkFile(in: folder)
    }

    private func mode(_ url: URL) throws -> Int { try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) }
    private func names() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] }

    @Test func itIsKeptForTheUserAloneAndInNoBackup() async throws {
        #expect(await file.link() == nil)
        try await file.keep(link)
        #expect(await file.link() == link)
        #expect(try mode(place) == 0o600 && mode(folder) == 0o700 && names() == ["link.json"])
        #expect(try URL(filePath: folder.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        let other = KeptLink(secret: PhoneSecret(String(repeating: "t", count: 43))!, name: nil)
        try await file.keep(other)
        #expect(await file.link() == other)
        #expect(names() == ["link.json"])
    }

    /// An app that ended in the middle, or somebody with other habits, has been there before.
    @Test func whatLiesThereIsPutRight() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        for name in ["link.json", "link.json.part"] {
            try Data("old".utf8).write(to: folder.appending(path: name))
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: folder.appending(path: name).path)
        }
        try await file.keep(link)
        #expect(await file.link() == link)
        #expect(try mode(place) == 0o600 && mode(folder) == 0o700 && names() == ["link.json"])
    }

    @Test(arguments: ["", "{", "{}", #"{"secret":"short"}"#, #"{"secret":7}"#, #"["a"]"#, "\u{0}\u{1}"])
    func aDamagedFileIsNone(text: String) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: place)
        #expect(await file.link() == nil)
        try await file.keep(link)
        #expect(await file.link() == link, "and another can be kept in its place")
    }

    @Test func aHugeFileIsNotReadWhole() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data((#"{"secret":"\#(String(repeating: "s", count: 43))","name":""# + String(repeating: "a", count: 5000) + #""}"#).utf8).write(to: place)
        #expect(await file.link() == nil)
    }

    @Test func droppedNothingIsLeft() async throws {
        try await file.keep(link)
        try Data().write(to: folder.appending(path: "link.json.part"))
        await file.drop()
        #expect(await file.link() == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        await file.drop()
        try await file.keep(link)
        try Data().write(to: folder.appending(path: "other"))
        await file.drop()
        #expect(names() == ["other"], "what is not ours stays")
    }

    @Test func whereNothingCanBeWrittenThatIsTold() async throws {
        try Data().write(to: scratch.file("NotchHub")) // a file where the folder should be
        await #expect(throws: LinkNotKept()) { try await file.keep(link) }
        let taken = LinkFile(in: scratch.file("taken"))
        try FileManager.default.createDirectory(at: scratch.file("taken/link.json/full"), withIntermediateDirectories: true)
        await #expect(throws: LinkNotKept()) { try await taken.keep(link) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.file("taken").path) == ["link.json"], "no secret is left beside it")
    }
}
