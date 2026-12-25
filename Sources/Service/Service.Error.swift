#if !hasFeature(Embedded)
    extension Service {
        public struct Error: Swift.Error {
            public let service: String

            public let reason: Reason

            public internal(set) var later: [Service.Error] = []
        }
    }

    extension Service.Error: CustomStringConvertible {
        public var description: String {
            var text = service
            switch reason {
            case .failed(let failure): text += " failed: \(failure)"
            case .late: text += " did not finish in time"
            }
            for error in later { text += "; \(error)" }
            return text
        }
    }
#endif
