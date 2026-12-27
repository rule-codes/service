import Async_Shutdown
import Clock_Concurrency
import Service
import Testing

@Suite struct `Service.Group Tests` {
    static let names = ["a", "b", "c"]

    static func outcome(of group: Service.Group) async -> Service.Error? {
        do throws(Service.Error) {
            try await group.run()
            return nil
        } catch {
            return error
        }
    }

    static func failure(_ error: Service.Error?) -> Broken? {
        guard case .failed(let failure) = error?.reason else { return nil }
        return failure as? Broken
    }

    @Test func `services run at once, and on a request the last started finishes first, each after the one before`() async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        let group = Service.Group(Self.names.map { log.service($0) })
        async let run: Void = shutdown.scope { () async throws(Service.Error) in try await group.run() }
        await log.wait(for: ["started a", "started b", "started c"])
        #expect(await log.ends.isEmpty)
        shutdown.request()
        try await run
        #expect(await log.ends == ["asked c", "asked b", "asked a"])
    }

    @Test func `a request made before the group runs finishes it in the same order`() async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        shutdown.request()
        let group = Service.Group(Self.names.map { log.service($0) })
        try await shutdown.scope { () async throws(Service.Error) in try await group.run() }
        #expect(await log.ends == ["asked c", "asked b", "asked a"])
    }

    @Test func `the next service is asked only when the one before is done`() async throws {
        let log = Log()
        let (gate, opener) = AsyncStream.makeStream(of: Void.self)
        let (requests, asker) = AsyncStream.makeStream(of: Int.self)
        let slow = Service("slow") {
            await log.add("started slow")
            do throws(CancellationError) { try await Async.Shutdown.wait() } catch { return }
            await log.add("asked slow")
            for await _ in gate { break }
            await log.add("done slow")
        }
        let group = Service.Group([log.service("a"), slow])
        async let run: Void = group.run(until: requests)
        await log.wait(for: ["started a", "started slow"])
        asker.yield(15)
        await log.wait(for: ["asked slow"])
        #expect(await log.ends == ["asked slow"])
        opener.yield()
        try await run
        #expect(await log.ends == ["asked slow", "done slow", "asked a"])
    }

    @Test func `a sequence of requests that ends without one asks nothing`() async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        let group = Service.Group([log.service("a")])
        async let run: Void = shutdown.scope { () async throws(Service.Error) in
            try await group.run(until: AsyncStream<Int> { $0.finish() })
        }
        await log.wait(for: ["started a"])
        #expect(await group.add(log.service("b")))
        #expect(await log.ends.isEmpty)
        shutdown.request()
        try await run
        #expect(await log.ends == ["asked b", "asked a"])
    }

    @Test(arguments: [0, 1, 2], [nil, Broken(number: 1)])
    func `a service that ends or fails finishes the others in order`(place: Int, failure: Broken?) async {
        let log = Log()
        var services = Self.names.map { log.service($0) }
        services[place] = Service("x") { () async throws(Broken) in if let failure { throw failure } }
        let error = await Self.outcome(of: Service.Group(services))
        var others = Self.names
        others.remove(at: place)
        #expect(await log.ends == others.reversed().map { "asked \($0)" })
        #expect(Self.failure(error) == failure)
        #expect(error?.service == (failure == nil ? nil : "x"))
    }

    @Test(arguments: [0, 1, 2], [nil, Broken(number: 1)])
    func `a service that ends or fails cancels the others`(place: Int, failure: Broken?) async {
        let log = Log()
        var services = Self.names.map { log.service($0) }
        services[place] = Service("x", ended: .cancel, failed: .cancel) { () async throws(Broken) in
            if let failure { throw failure }
        }
        let error = await Self.outcome(of: Service.Group(services))
        var others = Self.names
        others.remove(at: place)
        #expect(await Set(log.ends) == Set(others.map { "cancelled \($0)" }))
        #expect(Self.failure(error) == failure)
        #expect(error?.later.isEmpty != false)
    }

    @Test(arguments: [0, 1, 2], [nil, Broken(number: 1)])
    func `a service that ends or fails lets the others go on`(place: Int, failure: Broken?) async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        var services = Self.names.map { log.service($0) }
        services[place] = Service("x", ended: .proceed, failed: .proceed) { () async throws(Broken) in
            await log.add("started x")
            if let failure { throw failure }
        }
        let group = Service.Group(services)
        async let run: Void = shutdown.scope { () async throws(Service.Error) in try await group.run() }
        await log.wait(for: ["started x"])
        #expect(await log.ends.isEmpty)
        #expect(await group.add(log.service("d")))
        shutdown.request()
        try await run
        var others = Self.names + ["d"]
        others.remove(at: place)
        #expect(await log.ends == others.reversed().map { "asked \($0)" })
    }

    @Test func `the group ends when every service ended`() async throws {
        let group = Service.Group(Self.names.map { Service($0, ended: .proceed) {} })
        try await group.run()
        #expect(await !group.add(Service("d") {}))
    }

    @Test func `a service that does not finish in time is named, and the rest is cancelled`() async throws {
        let log = Log()
        let clock = Clock_Concurrency::Clock.Test()
        let shutdown = Async.Shutdown()
        let services = [log.service("a"), log.stubborn("b"), log.service("c")]
        let group = Service.Group(services, limit: .seconds(30), clock: Announcing(base: clock, log: log))
        async let outcome = shutdown.scope { await Self.outcome(of: group) }
        await log.wait(for: ["started a", "started b", "started c"])
        shutdown.request()
        await log.wait(for: ["asked c", "started limit"])
        await clock.advance(by: .seconds(29))
        #expect(await log.ends == ["asked c"])
        await clock.advance(by: .seconds(1))
        let error = try #require(await outcome)
        #expect(error.service == "b")
        #expect(error.description == "b did not finish in time")
        #expect(await Set(log.ends) == ["asked c", "cancelled b", "cancelled a"])
    }

    @Test func `a group that finishes in time leaves no sleep behind`() async throws {
        let log = Log()
        let clock = Clock_Concurrency::Clock.Test()
        let shutdown = Async.Shutdown()
        shutdown.request()
        let group = Service.Group(Self.names.map { log.service($0) }, limit: .seconds(30), clock: clock)
        try await shutdown.scope { () async throws(Service.Error) in try await group.run() }
        try clock.check()
        #expect(await log.ends == ["asked c", "asked b", "asked a"])
    }

    @Test(arguments: [Duration.seconds(Int64.max), .seconds(1.7e20)])
    func `a limit longer than the clock can hold is no limit to services that finish`(limit: Duration) async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        shutdown.request()
        let group = Service.Group(Self.names.map { log.service($0) }, limit: limit)
        try await shutdown.scope { () async throws(Service.Error) in try await group.run() }
        #expect(await log.ends == ["asked c", "asked b", "asked a"])
    }

    @Test(arguments: [(-1.7e20, 0, 1), (0, 0, 1), (30, 30, 1), (3_155_760_000, 3_155_760_000, 1), (8e9, 8e9, 3)])
    func `a limit ends after exactly its own time, slept in centuries`(limit: Double, slept: Double, sleeps: Int) async {
        let log = Log()
        let clock = Clock_Concurrency::Clock.Immediate()
        let start = clock.now
        let shutdown = Async.Shutdown()
        shutdown.request()
        let group = Service.Group([log.stubborn("a")], limit: .seconds(limit), clock: Announcing(base: clock, log: log))
        let error = await shutdown.scope { await Self.outcome(of: group) }
        #expect(error?.description == "a did not finish in time")
        #expect(start.duration(to: clock.now) == .seconds(slept))
        #expect(await log.entries.count { $0 == "started limit" } == sleeps)
    }

    @Test func `a second request while the group finishes starts no second limit`() async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        shutdown.request()
        let requests = AsyncStream<Int>(unfolding: {
            await log.wait(for: ["asked a", "started limit"])
            await log.add("asked again")
            return 15
        })
        let slow = Service("a") {
            do throws(CancellationError) { try await Async.Shutdown.wait() } catch { return }
            await log.add("asked a")
            await log.wait(for: ["asked again"])
        }
        let clock = Announcing(base: Clock_Concurrency::Clock.Test(), log: log)
        let group = Service.Group([slow], limit: .seconds(30), clock: clock)
        try await shutdown.scope { () async throws(Service.Error) in try await group.run(until: requests) }
        #expect(await log.entries.count { $0 == "started limit" } == 1)
    }

    @Test func `a limit that ends once every service finished tells no failure`() async throws {
        let log = Log()
        let clock = Announcing(base: Waking(), log: log)
        let shutdown = Async.Shutdown()
        shutdown.request()
        let group = Service.Group([log.service("a")], limit: .seconds(30), clock: clock)
        try await shutdown.scope { () async throws(Service.Error) in try await group.run() }
        #expect(await log.ends == ["asked a"])
    }

    @Test func `cancellation from outside cancels every service and is no failure`() async throws {
        let log = Log()
        let group = Service.Group(Self.names.map { log.service($0) } + [Service("d") { try await Self.sleep() }])
        let run = Task { await Self.outcome(of: group) }
        await log.wait(for: ["started a", "started b", "started c"])
        run.cancel()
        #expect(await run.value == nil)
        #expect(await Set(log.ends) == ["cancelled a", "cancelled b", "cancelled c"])
        #expect(await !group.add(log.service("e")))
    }

    static func sleep() async throws(CancellationError) {
        _ = await Log.cancelled()
        throw CancellationError()
    }

    @Test(arguments: Service.Sequel.allCases)
    func `a failure while finishing has its own sequel`(sequel: Service.Sequel) async {
        let log = Log()
        let shutdown = Async.Shutdown()
        shutdown.request()
        let failing = log.service("b", failed: sequel, failure: Broken(number: 2))
        let group = Service.Group([log.service("a"), failing, log.service("c")])
        let error = await shutdown.scope { await Self.outcome(of: group) }
        #expect(await log.ends == ["asked c", "asked b", sequel == .cancel ? "cancelled a" : "asked a"])
        #expect(Self.failure(error) == (sequel == .proceed ? nil : Broken(number: 2)))
    }

    @Test func `every failure is told, in the order in which they came`() async throws {
        let log = Log()
        let services = [
            log.service("a", failure: Broken(number: 3)),
            log.service("b", failure: Broken(number: 2)),
            Service("c") { () async throws(Broken) in throw Broken(number: 1) },
        ]
        let error = try #require(await Self.outcome(of: Service.Group(services)))
        #expect(error.service == "c")
        #expect(Self.failure(error) == Broken(number: 1))
        #expect(error.later.map(\.service) == ["b", "a"])
        #expect(error.description == "c failed: Broken(number: 1); b failed: Broken(number: 2); a failed: Broken(number: 3)")
    }

    @Test func `a service is added before and during the run, and refused once the group finishes`() async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        let group = Service.Group([log.service("a")])
        let late = Service("c") {
            await log.add("started c")
            do throws(CancellationError) { try await Async.Shutdown.wait() } catch { return }
            await log.add("asked c, takes d: \(await group.add(log.service("d")))")
        }
        #expect(await group.add(log.service("b")))
        async let run: Void = shutdown.scope { () async throws(Service.Error) in try await group.run() }
        await log.wait(for: ["started a", "started b"])
        #expect(await group.add(late))
        await log.wait(for: ["started c"])
        shutdown.request()
        try await run
        #expect(await log.ends == ["asked c, takes d: false", "asked b", "asked a"])
        #expect(await !group.add(log.service("e")))
    }

    @Test func `a group of none ends at once, and a group runs once`() async throws {
        let none = Service.Group()
        try await none.run()
        #expect(await !none.add(Service("a") {}))
        let log = Log()
        let once = Service.Group([Service("a") { await log.add("a") }])
        try await once.run()
        try await once.run()
        #expect(await log.entries == ["a"])
    }

    @Test func `a group is a service of another group and finishes in its turn`() async throws {
        let log = Log()
        let shutdown = Async.Shutdown()
        let inner = Service.Group([log.service("b"), log.service("c")])
        let group = Service.Group([
            log.service("a"), Service("inner") { () async throws(Service.Error) in try await inner.run() }, log.service("d"),
        ])
        async let run: Void = shutdown.scope { () async throws(Service.Error) in try await group.run() }
        await log.wait(for: ["started a", "started b", "started c", "started d"])
        shutdown.request()
        try await run
        #expect(await log.ends == ["asked d", "asked c", "asked b", "asked a"])
    }
}
