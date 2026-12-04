//
//  StubURLProtocol.swift
//  MailosaurTests
//

import Foundation

/// Answers every request with canned responses and records when each request arrived.
/// The nth request gets the nth response, and the last response repeats once the list runs out.
final class StubURLProtocol: URLProtocol {
    struct Response {
        var statusCode = 200
        var headers: [String: String] = [:]
        var body = Data()
    }

    private static let lock = NSLock()
    private static var responses: [Response] = [Response()]
    private static var times: [Date] = []

    static func reset(_ responses: [Response]) {
        lock.lock()
        defer { lock.unlock() }
        self.responses = responses
        times = []
    }

    static var requestTimes: [Date] {
        lock.lock()
        defer { lock.unlock() }
        return times
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let stub = Self.responses[min(Self.times.count, Self.responses.count - 1)]
        Self.times.append(Date())
        Self.lock.unlock()

        let response = HTTPURLResponse(url: request.url!, statusCode: stub.statusCode, httpVersion: "HTTP/1.1", headerFields: stub.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
