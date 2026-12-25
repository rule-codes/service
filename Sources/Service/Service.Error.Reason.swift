#if !hasFeature(Embedded)
    extension Service.Error {
        public enum Reason: Sendable {
            case failed(any Swift.Error)
            case late
        }
    }
#endif
