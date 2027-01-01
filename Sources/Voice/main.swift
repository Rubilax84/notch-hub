// Says sentences aloud for the hub: notch-voice <model> <SHA-256 of the model> [--silent]
// The hub starts it, speaks to it over stdin and stdout (Sources/VoiceTalk), and it ends by itself: docs/voice.md.
import Darwin
import Foundation

let words = CommandLine.arguments.dropFirst()
guard words.count >= 2, Confinement.begin() else { exit(64) }

let desk = Desk(
    maker: KokoroMaker(model: URL(filePath: words[1]), digest: words[2]),
    player: words.dropFirst(2).contains("--silent") ? SilentPlayer() : Speaker(),
    say: { HubLine.say($0, to: 1) },
    // At once, and nothing is tidied up: threads of the libraries may still be at work.
    end: { _exit(0) }
)
await desk.beginRest()
for await request in HubLine.requests(from: 0) { await desk.take(request) }
// The hub is gone, or does not want us any more.
DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { _exit(0) } // a device that takes nothing any more would keep us
await desk.leave()
_exit(0)
