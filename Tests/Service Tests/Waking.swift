import Clock_Concurrency

struct Waking: _Concurrency::Clock {
    typealias Duration = Clock_Concurrency::Clock.Test.Duration

    typealias Instant = Clock_Concurrency::Clock.Test.Instant

    let base = Clock_Concurrency::Clock.Test()

    var now: Instant { base.now }

    var minimumResolution: Duration { base.minimumResolution }

    nonisolated(nonsending)
        func sleep(until deadline: Instant, tolerance: Duration?) async throws
    { _ = await Log.cancelled() }
}
