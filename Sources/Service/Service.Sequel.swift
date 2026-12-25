#if !hasFeature(Embedded)
    extension Service {
        public enum Sequel: Sendable, Hashable, CaseIterable {
            case cancel
            case finish
            case proceed
        }
    }
#endif
