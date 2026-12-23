#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Service
    import Testing

    extension Allocations {
        static let idle = Service("idle") {}

        // CEILING: A service keeps the caller's closure in one of its own, which turns its typed error into a value.
        @Test
        func `a service allocates the closure around its work`() {
            Self.record("Service.init(_:ended:failed:run:)", expected: 1) {
                Benchmark.consume(Service("idle") {})
            }
        }

        // CEILING: A group is an actor with a stream of the tasks it starts: the actor, and the stream's two objects.
        @Test
        func `a group of none allocates itself and its stream`() {
            Self.record("Service.Group.init(_:limit:clock:)", expected: 3) {
                Benchmark.consume(Service.Group())
            }
        }

        // CEILING: A service that is added takes its place in the array and gets a request of its own;
        //   the group's own three are in the count.
        @Test(.timeLimit(.minutes(1)))
        func `an added service allocates its place and its request`() async {
            await Self.record("Service.Group.add(_:)", expected: 5) {
                let group = Service.Group()
                Benchmark.consume(await group.add(Self.idle))
            }
        }

        // CEILING: The group itself, and the stream of no requests.
        @Test(.timeLimit(.minutes(1)))
        func `a group of none allocates nothing more when it runs`() async {
            await Self.record("Service.Group.run()", expected: 6) {
                do throws(Service.Error) { try await Service.Group().run() } catch { Issue.record(error) }
            }
            await Self.record("Service.Group.run(until:)", expected: 7) {
                do throws(Service.Error) {
                    try await Service.Group().run(until: AsyncStream<Int> { $0.finish() })
                } catch {
                    Issue.record(error)
                }
            }
        }

        // CEILING: The failure is any error, and the text of one without a description of its own is read by reflection.
        @Test(.timeLimit(.minutes(1)))
        func `an error's text allocates what the failure's own text does`() async {
            do throws(Service.Error) {
                try await Service.Group([Service("idle") { throw CancellationError() }]).run()
                Issue.record("the service did not fail")
            } catch {
                Self.record("Service.Error.description", expected: 9) {
                    Benchmark.consume(error.description)
                }
            }
        }
    }
#endif
