import Foundation
import XCTest
@testable import HueCore

private actor StreamProbe {
    var events = 0
    func receive() { events += 1 }
}

final class BridgeTrustTests: XCTestCase {
    func testPinnedHTTPSOnFreshConnections() async throws {
        // URLProtocol stubs skip TLS. Exercise actual URLSession challenges on
        // both routes using a one-use certificate and no real credentials.
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Fixtures/local_bridge.py")
        let server = Process()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        server.arguments = ["python3", script.path]
        let output = Pipe()
        server.standardOutput = output
        try server.run()
        defer { if server.isRunning { server.terminate() } }
        let ready = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
            .split(whereSeparator: { $0.isWhitespace })
        guard ready.count == 2, let port = Int(ready[0]),
              let pin = Data(base64Encoded: String(ready[1])) else {
            return XCTFail("Local HTTPS fixture did not start.")
        }
        let host = "127.0.0.1"
        let base = try XCTUnwrap(URL(string: "https://\(host):\(port)"))
        let stream = URLRequest(url: base.appendingPathComponent("eventstream/clip/v2"))
        let probe = StreamProbe()
        let events = BridgeTransport.events.session(using: BridgeTrust(host: host, pin: pin))
        try await Bridge.receiveEvents(stream, in: events, headerTimeout: .seconds(5),
                                      connected: {}, changed: { await probe.receive() })
        let count = await probe.events
        XCTAssertEqual(count, 1)

        let delegate = BridgeTrust(host: host, pin: pin)
        let commands = BridgeTransport.commands.session(using: delegate)
        defer { commands.invalidateAndCancel() }
        let roomRequest = URLRequest(url: base.appendingPathComponent("clip/v2/resource/room"))
        let (_, response) = try await commands.data(for: roomRequest, delegate: delegate)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)

        for wrong in [BridgeTrust(host: host, pin: Data(repeating: 0, count: 32)),
                      BridgeTrust(host: "wrong.invalid", pin: pin)] {
            let invalid = BridgeTransport.events.session(using: wrong)
            do {
                try await Bridge.receiveEvents(stream, in: invalid, headerTimeout: .seconds(5),
                                               connected: { XCTFail("Untrusted connection opened") },
                                               changed: { XCTFail("Untrusted data received") })
                XCTFail("A different host or pin must be rejected")
            } catch {
                XCTAssertTrue(error is URLError || error is CancellationError)
            }
        }
    }

    func testFallbackForStreamTrustErrorsOnly() {
        XCTAssertTrue(EventRetry.requiresPolling(URLError(.serverCertificateUntrusted)))
        XCTAssertTrue(EventRetry.requiresPolling(URLError(.secureConnectionFailed)))
        XCTAssertFalse(EventRetry.requiresPolling(URLError(.networkConnectionLost)))
        XCTAssertFalse(EventRetry.requiresPolling(CancellationError()))
    }

    func testRoomBackupRoundTripAndPairingIsolation() throws {
        let first = Pairing(host: "192.168.2.2", key: "test-key", fingerprint: Data([1, 2]))
        let room = Room(id: "1", name: "Kitchen", archetype: "kitchen", group: "g",
                        level: 42, palette: [.warm, RGB(0.2, 0.4, 0.7)])
        let saved = SavedRooms([room], for: first)
        let data = try PropertyListEncoder().encode(saved)
        let result = try PropertyListDecoder().decode(SavedRooms.self, from: data)
        XCTAssertEqual(result.rooms, [room])
        XCTAssertTrue(result.belongs(to: try first.moved(to: "192.168.2.3")))
        XCTAssertFalse(result.belongs(to: Pairing(host: first.host, key: "new-key", fingerprint: first.fingerprint)))
        XCTAssertFalse(result.belongs(to: Pairing(host: first.host, key: first.key, fingerprint: Data([2, 3]))))
        XCTAssertNil(data.range(of: Data(first.key.utf8)))
    }
}
