import Service
import Testing

@Suite struct `Service Tests` {
    @Test func `a service has a name, and by default its end or failure finishes the others in order`() {
        let service = Service("mail") {}
        #expect(service.name == "mail")
        #expect(service.ended == .finish)
        #expect(service.failed == .finish)
    }
}
