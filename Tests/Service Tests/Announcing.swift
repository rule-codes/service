import Clock_Concurrency

struct Announcing: _Concurrency::Clock {
    typealias Duration = Clock_Concurrency::Clock.Test.Duration

    typealias Instant = Clock_Concurrency::Clock.Test.Instant

    let base: Clock_Concurrency::Clock.Test

    let log: Log

    var now: Instant { base.now }

    var minimumResolution: Duration { base.minimumResolution }

    nonisolated(nonsending)
        func sleep(until deadline: Instant, tolerance: Duration?) async throws
    {
        await log.add("started limit")
        try await base.sleep(until: deadline, tolerance: tolerance)
    }
}
