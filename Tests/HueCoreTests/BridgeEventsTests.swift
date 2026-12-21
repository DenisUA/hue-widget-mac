import Foundation
import XCTest
@testable import HueCore

// No real bridge, network traffic or Hue credentials. The URL path selects
// whether the fake bridge replies, stalls before headers or resets the stream.
private final class EventFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        if url.path == "/stall" { return }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(": hello\n\n".utf8))
        if url.path == "/silent" { return }
        if url.path == "/reset" {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        client?.urlProtocol(self, didLoad: Data("id: 1\ndata: []\n\n: keepalive\n\ndata: []\n\n".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private actor Recorder {
    var entries: [String] = []
    func record(_ event: String) { entries.append(event) }
}

final class BridgeEventsTests: XCTestCase {
    private func receive(_ path: String, recording: Recorder,
                         headerTimeout: Duration = .seconds(3)) async throws {
        let config = BridgeTransport.events.configuration
        config.protocolClasses = [EventFixture.self]
        config.timeoutIntervalForResource = 8
        let session = URLSession(configuration: config)
        let request = URLRequest(url: URL(string: "https://fixture.invalid/" + path)!)
        try await Bridge.receiveEvents(request, in: session, headerTimeout: headerTimeout,
                                       connected: { await recording.record("connected") },
                                       changed: { await recording.record("data") })
    }

    func testIdleWindowOutlastsRenewalWithoutSlowingControls() {
        let events = BridgeTransport.events.configuration
        XCTAssertEqual(BridgeTransport.commands.configuration.timeoutIntervalForRequest, 6)
        XCTAssertGreaterThan(BridgeTransport.renewal, .seconds(120))
        XCTAssertGreaterThan(Duration.seconds(events.timeoutIntervalForRequest), BridgeTransport.renewal)
        XCTAssertGreaterThan(Duration.seconds(events.timeoutIntervalForResource), BridgeTransport.renewal)
    }

    func testRetryBacksOffAndResetsAfterStableConnection() {
        var retry = EventRetry()
        let waits = (0..<7).map { _ in retry.next(after: .seconds(1)) }
        XCTAssertEqual(waits, [2, 4, 8, 16, 32, 60, 60].map { Duration.seconds($0) })
        XCTAssertEqual(retry.next(after: .seconds(120)), .seconds(2))
    }

    func testOnlyDataLinesTriggerChanges() async throws {
        let recording = Recorder()
        try await receive("normal", recording: recording)
        let entries = await recording.entries
        XCTAssertEqual(entries, ["connected", "data", "data"])
    }

    func testOpenSilentStreamSurvivesHeaderDeadlineUntilCancelled() async throws {
        let recording = Recorder()
        let task = Task {
            do { try await self.receive("silent", recording: recording, headerTimeout: .seconds(1)) }
            catch {
                if !Task.isCancelled { await recording.record("early disconnect") }
                throw error
            }
            if !Task.isCancelled { await recording.record("unexpected EOF") }
        }
        defer { task.cancel() }
        try await Task.sleep(for: .milliseconds(1400))
        let entries = await recording.entries
        XCTAssertEqual(entries, ["connected"])
        task.cancel()
        do { try await task.value }
        catch {
            XCTAssertTrue(error is CancellationError || (error as? URLError)?.code == .cancelled)
        }
    }

    func testStalledHandshakeIsCancelled() async {
        let recording = Recorder()
        do {
            try await receive("stall", recording: recording, headerTimeout: .milliseconds(150))
            XCTFail("Expected the handshake to be cancelled")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .cancelled)
        }
        let entries = await recording.entries
        XCTAssertTrue(entries.isEmpty)
    }

    func testConnectionResetIsReportedToReconnectLoop() async {
        do {
            try await receive("reset", recording: Recorder())
            XCTFail("A reset should end the current subscription")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .networkConnectionLost)
        }
    }
}
