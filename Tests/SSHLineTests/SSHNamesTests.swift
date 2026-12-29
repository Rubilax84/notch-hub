import Foundation
import RemoteHosts
@testable import SSHLine
import Testing
import TestSupport

struct SSHNamesTests {
    private let home: ScratchHome
    init() throws { home = try ScratchHome() }
    private var names: [String] { SSHNames(home: home.url).all().map(\.name) }

    @Test func areThoseOfTheUserInTheirOrder() throws {
        try home.write(".ssh/config", """
            # Host remark
            Host dev-vm build-vm # Host other
              HostName 10.0.0.7
              IdentityFile ~/.ssh/secret
            \tHOST = "quoted"
            host=short
            Host *.example.com !no web? dev-vm
            Host -oProxyCommand=x a;b last
            HostName nobody
            """)
        #expect(names == ["dev-vm", "build-vm", "quoted", "short", "last"])
    }

    @Test func aPlaceForCodeIsNoServer() throws {
        try home.write(".ssh/config", "Host github.com gh\n User git\nHost dev\n User dev\nHost gitlab.com\n User git\nMatch host x\n User git\nHost box\nMatch host x\n User git\n")
        #expect(names == ["dev", "box"])
    }

    @Test func includedFilesCount() throws {
        try home.write(".ssh/config", "Include conf.d/*.conf missing\nInclude ~/more \(home.url.path)/whole\nHost own\n")
        try home.write(".ssh/conf.d/b.conf", "Host b")
        try home.write(".ssh/conf.d/a.conf", "Host a")
        try home.write(".ssh/conf.d/c.txt", "Host c")
        try home.write("more", "Host more")
        try home.write("whole", "Host whole")
        #expect(names == ["a", "b", "more", "whole", "own"])
    }

    /// Two that include each other would be read for ever.
    @Test func aCircleEnds() throws {
        try home.write(".ssh/config", "Host a\nInclude config config\n")
        #expect(names == ["a"])
    }

    @Test func withoutSettingsThereAreNone() throws {
        #expect(names.isEmpty)
        try FileManager.default.createDirectory(at: home.url.appending(path: ".ssh"), withIntermediateDirectories: true)
        #expect(mkfifo(home.url.appending(path: ".ssh/config").path, 0o600) == 0 && names.isEmpty)
    }
}
