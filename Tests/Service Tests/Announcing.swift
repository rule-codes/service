import _Concurrency

struct Announcing<Base: Clock>: Clock where Base.Duration == Duration {
    let base: Base

    let log: Log

    var now: Base.Instant { base.now }

    var minimumResolution: Duration { base.minimumResolution }

    nonisolated(nonsending)
        func sleep(until deadline: Base.Instant, tolerance: Duration?) async throws
    {
        await log.add("started limit")
        try await base.sleep(until: deadline, tolerance: tolerance)
    }
}
