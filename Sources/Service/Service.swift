#if !hasFeature(Embedded)
    public struct Service: Sendable {
        public let name: String

        public let ended: Sequel

        public let failed: Sequel

        let run: @Sendable () async -> (any Swift.Error)?

        public init<Failure: Swift.Error>(
            _ name: String,
            ended: Sequel = .finish,
            failed: Sequel = .finish,
            run: @escaping @Sendable () async throws(Failure) -> Void
        ) {
            self.name = name
            self.ended = ended
            self.failed = failed
            self.run = {
                do throws(Failure) {
                    try await run()
                    return nil
                } catch {
                    return error
                }
            }
        }
    }
#endif
