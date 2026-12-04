//
//  PollingTests.swift
//  MailosaurTests
//

import Foundation
import Testing
@testable import Mailosaur

@Suite("Polling Tests", .serialized)
struct PollingTests {
    typealias Response = StubURLProtocol.Response

    private let server = "abcd1234"
    private let emptySearch = Data(#"{"items":[]}"#.utf8)
    private let toleranceMs = 10.0
    private let client: MailosaurClient

    init() {
        client = MailosaurClient(config: MailosaurConfig(apiKey: "test-key", baseUrl: URL(string: "https://mailosaur.test/")!))
        client.urlSession = StubURLProtocol.makeSession()
    }

    @Test("x-ms-delay is read as a list of milliseconds whose last value repeats, with a 1000 ms minimum")
    func pollDelayParsing() {
        #expect(MailosaurClient.pollDelay(header: nil, pollCount: 0) == 1000)
        #expect(MailosaurClient.pollDelay(header: "", pollCount: 3) == 1000)
        #expect(MailosaurClient.pollDelay(header: "500", pollCount: 0) == 1000)
        #expect(MailosaurClient.pollDelay(header: "1500", pollCount: 0) == 1500)
        #expect(MailosaurClient.pollDelay(header: "1000,1500,2000", pollCount: 0) == 1000)
        #expect(MailosaurClient.pollDelay(header: "1000,1500,2000", pollCount: 2) == 2000)
        #expect(MailosaurClient.pollDelay(header: "1000,1500,2000", pollCount: 9) == 2000)
        #expect(MailosaurClient.pollDelay(header: "1000, 1250", pollCount: 1) == 1250)
        #expect(MailosaurClient.pollDelay(header: "250,1250", pollCount: 0) == 1000)
    }

    @Test("Search waits 1000 ms between polls when there is no x-ms-delay header")
    func searchWithoutDelayHeaderWaitsOneSecond() async throws {
        StubURLProtocol.reset([Response(body: emptySearch)])

        let result = try await client.messages.search(server: server, criteria: MessageSearchCriteria(), timeout: 1500, errorOnTimeout: false)

        let gaps = requestGapsInMilliseconds()
        #expect(result.items.isEmpty)
        #expect(isAtLeast(gaps, [1000]), "gaps: \(gaps)")
    }

    @Test("Search follows the x-ms-delay list and repeats its last value")
    func searchFollowsDelayList() async throws {
        StubURLProtocol.reset([Response(headers: ["x-ms-delay": "1000,1200"], body: emptySearch)])

        _ = try await client.messages.search(server: server, criteria: MessageSearchCriteria(), timeout: 3600, errorOnTimeout: false)

        let gaps = requestGapsInMilliseconds()
        #expect(isAtLeast(gaps, [1000, 1200, 1200]), "gaps: \(gaps)")
    }

    @Test("Search waits 1000 ms when x-ms-delay asks for less")
    func searchWaitsAtLeastOneSecond() async throws {
        StubURLProtocol.reset([Response(headers: ["x-ms-delay": "500"], body: emptySearch)])

        _ = try await client.messages.search(server: server, criteria: MessageSearchCriteria(), timeout: 1500, errorOnTimeout: false)

        let gaps = requestGapsInMilliseconds()
        #expect(isAtLeast(gaps, [1000]), "gaps: \(gaps)")
    }

    @Test("Search stops polling before the next wait would pass the timeout")
    func searchStopsBeforeTimeout() async throws {
        StubURLProtocol.reset([Response(body: emptySearch)])
        let start = Date.now

        await #expect(throws: MailosaurError.self) {
            _ = try await client.messages.search(server: server, criteria: MessageSearchCriteria(), timeout: 1500)
        }

        let elapsedMs = Date.now.timeIntervalSince(start) * 1000
        #expect(StubURLProtocol.requestTimes.count == 2)
        #expect(elapsedMs < 1500)
    }

    @Test("Search timeout error reports the timeout that was given")
    func searchTimeoutMessageReportsTimeout() async throws {
        StubURLProtocol.reset([Response(headers: ["x-ms-delay": "5000"], body: emptySearch)])

        do {
            _ = try await client.messages.search(server: server, criteria: MessageSearchCriteria(), timeout: 1000)
            Issue.record("Expected the search to time out")
        } catch MailosaurError.generic(let message) {
            #expect(message.hasSuffix("timed out after 1000ms"))
        }

        #expect(StubURLProtocol.requestTimes.count == 1)
    }

    @Test("Preview download follows x-ms-delay in milliseconds, with a 1000 ms minimum")
    func previewFollowsDelayHeader() async throws {
        let image = Data([0x89, 0x50, 0x4E, 0x47])
        StubURLProtocol.reset([
            Response(statusCode: 202, headers: ["x-ms-delay": "500,1500"]),
            Response(statusCode: 202, headers: ["x-ms-delay": "500,1500"]),
            Response(body: image)
        ])

        let bytes = try await client.files.getPreview(id: "preview-id")

        let gaps = requestGapsInMilliseconds()
        #expect(bytes == image)
        #expect(isAtLeast(gaps, [1000, 1500]), "gaps: \(gaps)")
    }

    private func requestGapsInMilliseconds() -> [Double] {
        let times = StubURLProtocol.requestTimes
        return zip(times, times.dropFirst()).map { $1.timeIntervalSince($0) * 1000 }
    }

    private func isAtLeast(_ gaps: [Double], _ expectedMs: [Int]) -> Bool {
        gaps.count == expectedMs.count && zip(gaps, expectedMs).allSatisfy { $0 >= Double($1) - toleranceMs }
    }
}
