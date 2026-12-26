#if !hasFeature(Embedded)
    internal import Async_Shutdown

    extension Service.Group {
        struct Part: Sendable {
            let number: Int
            let service: Service
            let shutdown: Async.Shutdown

            init(number: Int, service: Service) {
                self.number = number
                self.service = service
                self.shutdown = Async.Shutdown()
            }
        }
    }
#endif
