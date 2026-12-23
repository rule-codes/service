import Async_Shutdown
import Service

actor Log {
    var entries: [String] = []

    var waiting: [(expected: Set<String>, continuation: CheckedContinuation<Void, Never>)] = []

    func add(_ entry: String) {
        entries.append(entry)
        for (expected, continuation) in waiting where expected.isSubset(of: entries) { continuation.resume() }
        waiting.removeAll { $0.expected.isSubset(of: entries) }
    }

    func wait(for expected: Set<String>) async {
        guard !expected.isSubset(of: entries) else { return }
        await withCheckedContinuation { waiting.append((expected, $0)) }
    }

    var ends: [String] { entries.filter { !$0.hasPrefix("started") } }
}

extension Log {
    nonisolated func service(
        _ name: String,
        ended: Service.Sequel = .finish,
        failed: Service.Sequel = .finish,
        failure: Broken? = nil
    ) -> Service {
        Service(name, ended: ended, failed: failed) { () async throws(Broken) in
            await self.add("started \(name)")
            do throws(CancellationError) {
                try await Async.Shutdown.wait()
                await self.add("asked \(name)")
            } catch {
                await self.add("cancelled \(name)")
            }
            if let failure { throw failure }
        }
    }

    nonisolated func stubborn(_ name: String) -> Service {
        Service(name) {
            await self.add("started \(name)")
            for await _ in AsyncStream<Never>(unfolding: { await Self.cancelled() }) {}
            await self.add("cancelled \(name)")
        }
    }

    static func cancelled() async -> Never? {
        let (stream, continuation) = AsyncStream.makeStream(of: Never.self)
        for await _ in stream {}
        continuation.finish()
        return nil
    }
}

struct Broken: Swift.Error, Equatable {
    let number: Int
}
