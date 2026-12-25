#if !hasFeature(Embedded)
    internal import Async_Shutdown

    extension Service {
        public actor Group {
            let limit: Duration?

            let clock: any Clock<Duration>

            let tasks: AsyncStream<@Sendable () async -> Void>

            let starter: AsyncStream<@Sendable () async -> Void>.Continuation

            var phase = Phase.waiting

            var parts: [Part]

            var issued: Int

            var errors: [Service.Error] = []

            public init(
                _ services: [Service] = [],
                limit: Duration? = nil,
                clock: some Clock<Duration> = ContinuousClock()
            ) {
                self.limit = limit
                self.clock = clock
                (tasks, starter) = AsyncStream.makeStream()
                parts = services.enumerated().map { Part(number: $0.offset, service: $0.element) }
                issued = services.count
            }
        }
    }

    extension Service.Group {
        public func add(_ service: Service) -> Bool {
            guard phase == .waiting || phase == .running else { return false }
            let part = Part(number: issued, service: service)
            issued += 1
            parts.append(part)
            if phase == .running { start(part) }
            return true
        }

        public func run() async throws(Service.Error) {
            try await run(until: AsyncStream<Never> { $0.finish() })
        }

        public func run<Requests: AsyncSequence & Sendable>(
            until requests: Requests
        ) async throws(Service.Error) where Requests.Failure == Never {
            guard phase == .waiting else { return }
            guard !parts.isEmpty else { return cancel() }
            phase = .running
            starter.yield {
                do throws(CancellationError) { try await Async.Shutdown.wait() } catch { return }
                await self.finish()
            }
            starter.yield {
                for await _ in requests {
                    await self.finish()
                    return
                }
            }
            for part in parts { start(part) }
            await withDiscardingTaskGroup { group in
                for await task in tasks { group.addTask { await task() } }
                cancel()
                group.cancelAll()
            }
            guard var error = errors.first else { return }
            error.later = Array(errors.dropFirst())
            throw error
        }
    }

    extension Service.Group {
        private func start(_ part: Part) {
            starter.yield {
                let failure = await Async.Shutdown.shielding {
                    await part.shutdown.scope { await part.service.run() }
                }
                await self.end(part, failure: failure)
            }
        }

        private func finish() {
            guard phase == .running else { return }
            phase = .finishing
            if let limit {
                starter.yield { [clock] in
                    do { try await clock.sleep(for: limit) } catch { return }
                    await self.expire()
                }
            }
            parts.last?.shutdown.request()
        }

        private func expire() {
            guard phase == .finishing, let part = parts.last else { return }
            errors.append(Service.Error(service: part.service.name, reason: .late))
            cancel()
        }

        private func cancel() {
            phase = .over
            starter.finish()
        }

        private func end(_ part: Part, failure: (any Swift.Error)?) {
            let isAsked = part.shutdown.isRequested
            parts.removeAll { $0.number == part.number }
            let isCancelled = phase == .over || Task.isCancelled
            let sequel = failure == nil ? part.service.ended : part.service.failed
            if let failure, isCancelled ? !(failure is CancellationError) : sequel != .proceed {
                errors.append(Service.Error(service: part.service.name, reason: .failed(failure)))
            }
            guard !isCancelled else { return }
            guard !parts.isEmpty else { return cancel() }
            switch sequel {
            case .cancel where failure != nil || !isAsked: cancel()

            case .finish where phase == .running: finish()

            case .cancel, .finish, .proceed: if isAsked { parts.last?.shutdown.request() }
            }
        }
    }
#endif
