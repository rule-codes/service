#if !hasFeature(Embedded)
    internal import Async_Shutdown

    extension Service.Group {
        struct Part: Sendable {
            let number: Int
            let service: Service
            let shutdown = Async.Shutdown()
        }
    }
#endif
