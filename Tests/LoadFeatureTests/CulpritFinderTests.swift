import LoadCore
@testable import LoadFeature
import SpokenWords
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct CulpritFinderTests {
    private let source = FakeLoad()
    private final class Clock { var now = ContinuousClock.now }
    private let clock = Clock()

    private func sample(_ name: String, hasJobs: Bool = true) -> LoadSample {
        var sample = LoadSample()
        sample.memoryHolder = .known(MemoryHolder(name: name, bytes: 1))
        sample.jobs = hasJobs ? .known([Job(id: .init(process: 1, start: 1), name: name, share: 1)]) : .pending
        return sample
    }

    @Test func itMeasuresOnlyWhenAskedAndNoLongerThanItTakes() async {
        let finder = CulpritFinder(source, now: { [clock] in clock.now }), spoken = Strain.memory.spoken(with: finder)
        #expect(source.told.starts == 0 && spoken.phrase()?.named == "Your Mac is low on memory.")
        spoken.gather()
        spoken.gather()
        #expect(await eventually { source.told.listening == 1 } && source.told.starts == 1)
        source.told.say(sample("Chrome", hasJobs: false))
        #expect(await eventually { spoken.phrase()?.named == "Your Mac is low on memory. Chrome is using the most." })
        #expect(source.told.listening == 1)
        source.told.say(sample("Xcode"))
        #expect(await eventually { source.told.listening == 0 } && spoken.phrase()?.named.contains("Xcode") == true)
        clock.now += CulpritFinder.holds
        #expect(finder.sample == nil, "who it was then may not be it now")
        #expect(await eventually { spoken.gather(); return source.told.starts == 2 })
        source.told.finish()
    }

    @Test func aMacThatNeverTellsIsNotAskedForEver() async {
        let finder = CulpritFinder(source)
        finder.look()
        #expect(await eventually { source.told.listening == 1 })
        for name in ["a", "b", "c"] {
            source.told.say(sample(name, hasJobs: false))
            #expect(await eventually { finder.sample?.memoryHolder.value?.name == name })
        }
        #expect(await eventually { source.told.listening == 0 })
    }
}
