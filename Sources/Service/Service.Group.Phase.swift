#if !hasFeature(Embedded)
    extension Service.Group {
        enum Phase {
            case waiting
            case running
            case finishing
            case over
        }
    }
#endif
