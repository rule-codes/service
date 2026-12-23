extension Service {
    public struct Error: Swift.Error {
        public let service: String

        public let reason: Reason

        public internal(set) var later: [Service.Error] = []
    }
}

extension Service.Error: CustomStringConvertible {
    public var description: String {
        let first =
            switch reason {
            case .failed(let failure): "\(service) failed: \(failure)"
            case .late: "\(service) did not finish in time"
            }
        return ([first] + later.map(\.description)).joined(separator: "; ")
    }
}
