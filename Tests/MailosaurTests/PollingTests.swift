//
//  PollingTests.swift
//  MailosaurTests
//

import Foundation
import Testing
@testable import Mailosaur

@Suite("Polling Tests", .serialized)
struct PollingTests {
    private let server = "abcd1234"
    private let criteria = MessageSearchCriteria()
    private let client: MailosaurClient
    private let clock: FakeClock

    init() {
        let clock = FakeClock()
        let client = MailosaurClient(config: MailosaurConfig(apiKey: "placeholder-api-key", baseUrl: URL(string: "https://mailosaur.test/")!))
        client.urlSession = StubURLProtocol.session
        client.now = { clock.now }
        client.sleep = { clock.sleep(nanoseconds: $0) }
        self.clock = clock
        self.client = client
    }

    @Test("search waits 1000 ms when there is no delay header")
    func searchWaits1000MsWhenThereIsNoDelayHeader() async throws {
        StubURLProtocol.respond(.empty(nil), then: .match(nil))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 60000)

        #expect(clock.waits == [1000])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(result.items.map { $0.id } == [Response.matchId])
    }

    @Test("search waits a sub-second delay as given")
    func searchWaitsASubSecondDelayAsGiven() async throws {
        StubURLProtocol.respond(.empty("500"), then: .match("500"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 60000)

        #expect(clock.waits == [500])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(result.items.map { $0.id } == [Response.matchId])
    }

    @Test("search waits a delay over one second as given")
    func searchWaitsADelayOverOneSecondAsGiven() async throws {
        StubURLProtocol.respond(.empty("1500"), then: .match("1500"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 60000)

        #expect(clock.waits == [1500])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(result.items.map { $0.id } == [Response.matchId])
    }

    @Test("search uses each listed delay in turn, then repeats the last")
    func searchUsesEachListedDelayInTurnThenRepeatsTheLast() async throws {
        StubURLProtocol.respond(.empty("1000,2000,3000"), times: 4, then: .match("1000,2000,3000"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 60000)

        #expect(clock.waits == [1000, 2000, 3000, 3000])
        #expect(StubURLProtocol.requestCount == 5)
        #expect(result.items.map { $0.id } == [Response.matchId])
    }

    @Test("search stops before a wait that would pass the timeout")
    func searchStopsBeforeAWaitThatWouldPassTheTimeout() async throws {
        StubURLProtocol.respond(.empty("1000,2000,3000"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 5000, errorOnTimeout: false)

        #expect(clock.waits == [1000, 2000])
        #expect(StubURLProtocol.requestCount == 3)
        #expect(result.items.isEmpty)
    }

    @Test("search throws a timeout error when nothing matches in time")
    func searchThrowsATimeoutErrorWhenNothingMatchesInTime() async throws {
        StubURLProtocol.respond(.empty("1000,2000,3000"))

        let message = try await genericErrorMessage {
            _ = try await client.messages.search(server: server, criteria: criteria, timeout: 5000)
        }

        #expect(clock.waits == [1000, 2000])
        #expect(StubURLProtocol.requestCount == 3)
        #expect(message?.hasPrefix("No matching messages found in time") == true)
    }

    @Test("search treats a delay that is not a number as 1000 ms")
    func searchTreatsADelayThatIsNotANumberAs1000Ms() async throws {
        StubURLProtocol.respond(.empty("abc,,+500,-500,1500"), times: 5, then: .match("abc,,+500,-500,1500"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 60000)

        #expect(clock.waits == [1000, 1000, 1000, 1000, 1500])
        #expect(StubURLProtocol.requestCount == 6)
        #expect(result.items.map { $0.id } == [Response.matchId])
    }

    @Test("search still waits when the wait ends exactly at the timeout")
    func searchStillWaitsWhenTheWaitEndsExactlyAtTheTimeout() async throws {
        StubURLProtocol.respond(.empty("1000,2000,3000"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 6000, errorOnTimeout: false)

        #expect(clock.waits == [1000, 2000, 3000])
        #expect(StubURLProtocol.requestCount == 4)
        #expect(result.items.isEmpty)
    }

    @Test("search measures elapsed time in milliseconds")
    func searchMeasuresElapsedTimeInMilliseconds() async throws {
        StubURLProtocol.respond(.empty("700,1500"))

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 2000, errorOnTimeout: false)

        #expect(clock.waits == [700])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(result.items.isEmpty)
    }

    @Test("search reads the delay from the latest response")
    func searchReadsTheDelayFromTheLatestResponse() async throws {
        StubURLProtocol.respond([.empty("500"), .empty("1500"), .match(nil)])

        let result = try await client.messages.search(server: server, criteria: criteria, timeout: 60000)

        #expect(clock.waits == [500, 1500])
        #expect(StubURLProtocol.requestCount == 3)
        #expect(result.items.map { $0.id } == [Response.matchId])
    }

    @Test("preview waits 1000 ms when there is no delay header")
    func previewWaits1000MsWhenThereIsNoDelayHeader() async throws {
        StubURLProtocol.respond(.pending(nil), then: .ready(nil))

        let bytes = try await client.files.getPreview(id: "preview-id")

        #expect(clock.waits == [1000])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(bytes == Response.image)
    }

    @Test("preview waits a sub-second delay as given")
    func previewWaitsASubSecondDelayAsGiven() async throws {
        StubURLProtocol.respond(.pending("500"), then: .ready("500"))

        let bytes = try await client.files.getPreview(id: "preview-id")

        #expect(clock.waits == [500])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(bytes == Response.image)
    }

    @Test("preview waits a delay over one second as given")
    func previewWaitsADelayOverOneSecondAsGiven() async throws {
        StubURLProtocol.respond(.pending("1500"), then: .ready("1500"))

        let bytes = try await client.files.getPreview(id: "preview-id")

        #expect(clock.waits == [1500])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(bytes == Response.image)
    }

    @Test("preview uses each listed delay in turn, then repeats the last")
    func previewUsesEachListedDelayInTurnThenRepeatsTheLast() async throws {
        StubURLProtocol.respond(.pending("1000,2000,3000"), times: 4, then: .ready("1000,2000,3000"))

        let bytes = try await client.files.getPreview(id: "preview-id")

        #expect(clock.waits == [1000, 2000, 3000, 3000])
        #expect(StubURLProtocol.requestCount == 5)
        #expect(bytes == Response.image)
    }

    @Test("preview treats a delay that is not a number as 1000 ms")
    func previewTreatsADelayThatIsNotANumberAs1000Ms() async throws {
        StubURLProtocol.respond(.pending("abc,,+500,-500,1500"), times: 5, then: .ready("abc,,+500,-500,1500"))

        let bytes = try await client.files.getPreview(id: "preview-id")

        #expect(clock.waits == [1000, 1000, 1000, 1000, 1500])
        #expect(StubURLProtocol.requestCount == 6)
        #expect(bytes == Response.image)
    }

    @Test("preview throws a timeout error when the preview is not ready in time")
    func previewThrowsATimeoutErrorWhenThePreviewIsNotReadyInTime() async throws {
        StubURLProtocol.respond(.pending("60000"))

        let message = try await genericErrorMessage {
            _ = try await client.files.getPreview(id: "preview-id")
        }

        #expect(clock.waits == [60000, 60000])
        #expect(StubURLProtocol.requestCount == 3)
        #expect(message?.hasPrefix("An email preview was not generated in time") == true)
    }

    @Test("preview measures elapsed time in milliseconds")
    func previewMeasuresElapsedTimeInMilliseconds() async throws {
        StubURLProtocol.respond(.pending("60700,59500"))

        let message = try await genericErrorMessage {
            _ = try await client.files.getPreview(id: "preview-id")
        }

        #expect(clock.waits == [60700])
        #expect(StubURLProtocol.requestCount == 2)
        #expect(message?.hasPrefix("An email preview was not generated in time") == true)
    }

    @Test("preview reads the delay from the latest response")
    func previewReadsTheDelayFromTheLatestResponse() async throws {
        StubURLProtocol.respond([.pending("500"), .pending("1500"), .ready(nil)])

        let bytes = try await client.files.getPreview(id: "preview-id")

        #expect(clock.waits == [500, 1500])
        #expect(StubURLProtocol.requestCount == 3)
        #expect(bytes == Response.image)
    }

    private typealias Response = StubURLProtocol.Response

    /// The message of the `MailosaurError.generic` that `operation` throws, or nil if it throws nothing.
    /// Any other error is rethrown, so it fails the test.
    private func genericErrorMessage(_ operation: () async throws -> Void) async throws -> String? {
        do {
            try await operation()
        } catch MailosaurError.generic(let message) {
            return message
        }
        return nil
    }
}

private final class FakeClock {
    private(set) var waits: [Int] = []
    private var elapsedMilliseconds = 0

    var now: Date { Date(timeIntervalSinceReferenceDate: Double(elapsedMilliseconds) / 1000) }

    func sleep(nanoseconds: UInt64) {
        let milliseconds = Int(nanoseconds / NSEC_PER_MSEC)
        waits.append(milliseconds)
        elapsedMilliseconds += milliseconds
    }
}

private final class StubURLProtocol: URLProtocol {
    struct Response {
        static let matchId = "match-id"
        static let image = Data([0x89, 0x50, 0x4E, 0x47])

        var statusCode = 200
        var delay: String?
        var body = Data()

        static func empty(_ delay: String?) -> Response {
            Response(delay: delay, body: Data(#"{"items":[]}"#.utf8))
        }

        static func match(_ delay: String?) -> Response {
            Response(delay: delay, body: Data(#"{"items":[{"id":"\#(matchId)","type":"Email","from":[],"to":[],"cc":[],"bcc":[],"received":"2026-01-01T00:00:00Z","subject":"Match","summary":"","server":"abcd1234"}]}"#.utf8))
        }

        static func pending(_ delay: String?) -> Response {
            Response(statusCode: 202, delay: delay)
        }

        static func ready(_ delay: String?) -> Response {
            Response(delay: delay, body: image)
        }
    }

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }()

    private static let requestLimit = 20
    private static let lock = NSLock()
    private static var responses: [Response] = []
    private static var requests = 0

    /// Answers the next `times` requests with `response`, then `last` if given. The final response repeats.
    static func respond(_ response: Response, times: Int = 1, then last: Response? = nil) {
        respond(Array(repeating: response, count: times) + (last.map { [$0] } ?? []))
    }

    /// Answers each request with the next of `responses`. The final response repeats.
    static func respond(_ responses: [Response]) {
        lock.lock()
        defer { lock.unlock() }
        self.responses = responses
        requests = 0
    }

    static var requestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        Self.requests += 1
        let requestNumber = Self.requests
        let stub = Self.responses[min(requestNumber, Self.responses.count) - 1]
        Self.lock.unlock()

        guard requestNumber <= Self.requestLimit else {
            let message = "StubURLProtocol received more than \(Self.requestLimit) requests, so polling never stopped."
            Issue.record(Comment(rawValue: message))
            client?.urlProtocol(self, didFailWithError: NSError(domain: "StubURLProtocol", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))
            return
        }

        var headers: [String: String] = [:]
        headers["x-ms-delay"] = stub.delay
        let response = HTTPURLResponse(url: request.url!, statusCode: stub.statusCode, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
