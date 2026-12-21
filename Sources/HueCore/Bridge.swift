import Foundation
import Security
import CryptoKit
import Darwin

public struct Pairing: Codable, Sendable, Equatable {
    public let host: String
    let key: String
    let fingerprint: Data

    public static func validHost(_ string: String) -> Bool {
        var address = in_addr()
        guard string.utf8.count <= 15, !string.utf8.contains(0),
              inet_pton(AF_INET, string, &address) == 1 else { return false }
        let octets = string.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4 else { return false }
        return octets[0] == 10 || (octets[0] == 192 && octets[1] == 168)
            || (octets[0] == 172 && (16...31).contains(octets[1]))
    }

    public func moved(to ip: String) throws -> Pairing {
        guard Self.validHost(ip) else { throw BridgeFailure(message: "Enter a private IPv4 address.") }
        return Pairing(host: ip, key: key, fingerprint: fingerprint)
    }
}

// Only local diagnostics. The provider records the last entry it prepared,
// without room names, device identifiers, addresses or credentials.
public struct WidgetReceipt: Codable, Sendable {
    public let version: String
    public let count: Int
    public let status: String
    public let date: Date

    public init(version: String, count: Int, status: String) {
        self.version = version
        self.count = count
        self.status = status
        date = .now
    }
}

public enum Vault {
    private static func query(_ account: String = "primary") -> [String: Any] {
        var attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "HueWidget.localBridge",
            kSecAttrAccount as String: account
        ]
        if let group = Bundle.main.object(forInfoDictionaryKey: "HueAccessGroup") as? String,
           !group.isEmpty {
            attributes[kSecUseDataProtectionKeychain as String] = true
            attributes[kSecAttrAccessGroup as String] = group
        }
        return attributes
    }

    private static func check(_ status: OSStatus) throws {
        if status != errSecSuccess {
            throw BridgeFailure(message: "Keychain error \(status). Check signing and Keychain Sharing.")
        }
    }

    public static func read() throws -> Pairing? {
        guard let data = try readData("primary") else { return nil }
        return try JSONDecoder().decode(Pairing.self, from: data)
    }

    private static func readData(_ account: String) throws -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return result as? Data
    }

    public static func save(_ pairing: Pairing) throws {
        try store(JSONEncoder().encode(pairing), account: "primary")
    }

    private static func store(_ data: Data, account: String) throws {
        let q = query(account)
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(q as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            try check(SecItemAdd(q.merging(values) { _, new in new } as CFDictionary, nil))
        } else { try check(status) }
    }

    private static let cacheAccount = "rooms.v1"

    public static func cachedRooms(for pairing: Pairing) -> SavedRooms? {
        guard let data = try? readData(cacheAccount),
              let saved = try? PropertyListDecoder().decode(SavedRooms.self, from: data),
              saved.belongs(to: pairing) else { return nil }
        return saved
    }

    public static func remember(_ rooms: [Room], for pairing: Pairing) throws {
        let saved = SavedRooms(rooms, for: pairing)
        try store(PropertyListEncoder().encode(saved), account: cacheAccount)
    }

    private static let iconsAccount = "room.icons.v1"

    public static func roomIcons(for pairing: Pairing) throws -> RoomIconPreferences {
        guard let data = try readData(iconsAccount) else { return RoomIconPreferences() }
        let saved = try PropertyListDecoder().decode(SavedRoomIcons.self, from: data)
        return saved.belongs(to: pairing) ? saved.preferences : RoomIconPreferences()
    }

    public static func saveRoomIcons(_ preferences: RoomIconPreferences, for pairing: Pairing) throws {
        let saved = SavedRoomIcons(preferences, for: pairing)
        try store(PropertyListEncoder().encode(saved), account: iconsAccount)
    }

    private static let receiptAccount = "board.receipt"

    public static func recordWidget(_ receipt: WidgetReceipt) throws {
        try store(PropertyListEncoder().encode(receipt), account: receiptAccount)
    }

    public static func widgetReceipt() throws -> WidgetReceipt? {
        guard let data = try readData(receiptAccount) else { return nil }
        return try PropertyListDecoder().decode(WidgetReceipt.self, from: data)
    }

    public static func clear() throws {
        for account in ["primary", cacheAccount, receiptAccount, iconsAccount] {
            let result = SecItemDelete(query(account) as CFDictionary)
            if result != errSecItemNotFound { try check(result) }
        }
    }
}

// Scope appearance choices to the bridge certificate, not its address or API key.
struct SavedRoomIcons: Codable, Sendable {
    private let identity: Data
    let preferences: RoomIconPreferences

    init(_ preferences: RoomIconPreferences, for pairing: Pairing) {
        identity = pairing.fingerprint
        self.preferences = preferences
    }

    func belongs(to pairing: Pairing) -> Bool { identity == pairing.fingerprint }
}

// Stored separately from credentials, in the existing shared Keychain group.
// A new pairing must never inherit the previous household's room names.
public struct SavedRooms: Codable, Sendable {
    private let identity: Data
    public let rooms: [Room]
    public let date: Date

    private static func identity(for pairing: Pairing) -> Data {
        Data(SHA256.hash(data: pairing.fingerprint + Data(pairing.key.utf8)))
    }

    init(_ rooms: [Room], for pairing: Pairing) {
        self.rooms = rooms
        self.identity = Self.identity(for: pairing)
        self.date = .now
    }

    func belongs(to pairing: Pairing) -> Bool { identity == Self.identity(for: pairing) }
}

// A new, ephemeral session for each pairing. The only unpinned request is the
// button-authorized POST /api. It never includes an existing application key.
final class BridgeTrust: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let host: String
    private let lock = NSLock()
    private var pin: Data?
    var fingerprint: Data? { lock.withLock { pin } }

    init(host: String, pin: Data?) {
        self.host = host
        self.pin = pin
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        authenticate(challenge, completionHandler)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        authenticate(challenge, completionHandler)
    }

    private func authenticate(_ challenge: URLAuthenticationChallenge,
                              _ completionHandler: (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.host == host, space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = space.serverTrust,
              let certificate = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let digest = Data(SHA256.hash(data: SecCertificateCopyData(certificate) as Data))
        let matches = lock.withLock {
            if pin == nil { pin = digest }
            return pin == digest
        }
        if matches { completionHandler(.useCredential, URLCredential(trust: trust)) }
        else { completionHandler(.cancelAuthenticationChallenge, nil) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// Limit the wait for *headers* separately from silence on an open event stream.
// A Hue bridge can legitimately send no data for hours while the lights are idle.
enum BridgeTransport {
    case commands, events

    var configuration: URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.tlsMinimumSupportedProtocolVersion = .TLSv12
        config.timeoutIntervalForRequest = self == .events ? 86_400 : 6
        return config
    }

    func session(using trust: BridgeTrust) -> URLSession {
        URLSession(configuration: configuration, delegate: trust, delegateQueue: nil)
    }

    static let renewal: Duration = .seconds(21_600)
}

public struct EventRetry: Sendable {
    public static func requiresPolling(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        switch code {
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot, .secureConnectionFailed, .userCancelledAuthentication:
            return true
        default:
            return false
        }
    }

    private var delay = 2
    public init() {}

    public mutating func next(after lifetime: Duration) -> Duration {
        if lifetime >= .seconds(30) { delay = 2 }
        defer { delay = min(60, delay * 2) }
        return .seconds(delay)
    }
}

public final class Bridge: Sendable {
    private let trust: BridgeTrust
    private let session: URLSession
    private let key: String?

    private init(ip: String, key: String?, pin: Data?) throws {
        guard Pairing.validHost(ip) else { throw BridgeFailure(message: "Enter a private IPv4 address.") }
        self.key = key
        let delegate = BridgeTrust(host: ip, pin: pin)
        trust = delegate
        session = BridgeTransport.commands.session(using: delegate)
    }

    public convenience init(_ pairing: Pairing) throws {
        try self.init(ip: pairing.host, key: pairing.key, pin: pairing.fingerprint)
    }

    deinit { session.finishTasksAndInvalidate() }

    private func request(_ path: String, method: String = "GET", body: Data? = nil) -> URLRequest {
        var req = URLRequest(url: URL(string: "https://\(trust.host)\(path)")!)
        req.httpMethod = method
        if let key { req.setValue(key, forHTTPHeaderField: "hue-application-key") }
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    private static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw BridgeFailure(message: code == 403 ? "Bridge access revoked. Pair again." : "Bridge HTTP error \(code).")
        }
    }

    private func fetch(_ req: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: req, delegate: trust)
        try Self.validate(response)
        return data
    }

    public static func pair(ip: String) async throws -> Pairing {
        struct Answer: Decodable {
            struct Registration: Decodable { let username: String }
            struct Failure: Decodable { let description: String?; let type: Int? }
            let success: Registration?
            let error: Failure?
        }
        let bridge = try Bridge(ip: ip, key: nil, pin: nil)
        let body = Data(#"{"devicetype":"huewidget#mac"}"#.utf8)
        let result = try await bridge.fetch(bridge.request("/api", method: "POST", body: body))
        let answer = try JSONDecoder().decode([Answer].self, from: result).first
        guard let key = answer?.success?.username, !key.isEmpty, let pin = bridge.trust.fingerprint else {
            if answer?.error?.type == 101 { throw BridgeFailure(message: "Press the bridge button first, then click Pair.") }
            throw BridgeFailure(message: answer?.error?.description ?? "Pairing failed. Check the bridge address.")
        }
        return Pairing(host: ip, key: key, fingerprint: pin)
    }

    public func rooms() async throws -> [Room] {
        async let rooms = fetch(request("/clip/v2/resource/room"))
        async let lights = fetch(request("/clip/v2/resource/light"))
        // A bridge without group readback still has usable individual lights.
        async let groups = try? fetch(request("/clip/v2/resource/grouped_light"))
        let data = try await (rooms, lights, groups)
        try Task.checkCancellation()
        return try Rooms.decode(rooms: data.0, lights: data.1, groups: data.2)
    }

    public func set(_ group: String, _ command: RoomCommand) async throws {
        struct Acknowledgement: Decodable {}
        guard UUID(uuidString: group) != nil else { throw BridgeFailure(message: "Invalid room group.") }
        let data = try await fetch(request("/clip/v2/resource/grouped_light/\(group)", method: "PUT", body: command.body))
        _ = try JSONDecoder().decode(HueReply<Acknowledgement>.self, from: data).checked()
    }

    public func listen(connected: @escaping @Sendable () async -> Void = {},
                       _ changed: @escaping @Sendable () async -> Void) async throws {
        guard let pin = trust.fingerprint else {
            throw BridgeFailure(message: "Missing bridge identity.")
        }
        var req = request("/eventstream/clip/v2")
        req.timeoutInterval = BridgeTransport.events.configuration.timeoutIntervalForRequest
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        // Preserve certificate pinning and redirect rejection. Cancelling this
        // session never interrupts a room update or a pending dimmer command.
        let eventTrust = BridgeTrust(host: trust.host, pin: pin)
        let events = BridgeTransport.events.session(using: eventTrust)
        try await Self.receiveEvents(req, in: events, connected: connected, changed: changed)
    }

    static func receiveEvents(_ req: URLRequest, in events: URLSession,
                              headerTimeout: Duration = .seconds(15),
                              connected: @escaping @Sendable () async -> Void,
                              changed: @escaping @Sendable () async -> Void) async throws {
        func cancelAfter(_ interval: Duration) -> Task<Void, Never> {
            Task {
                do { try await Task.sleep(for: interval) } catch { return }
                events.invalidateAndCancel()
            }
        }

        defer { events.invalidateAndCancel() }
        try Task.checkCancellation()
        let opening = cancelAfter(headerTimeout)
        defer { opening.cancel() }
        // Pass the pinning delegate directly to the async task as well as the session.
        let (bytes, response) = try await events.bytes(for: req, delegate: events.delegate as? URLSessionTaskDelegate)
        opening.cancel()
        try Task.checkCancellation()
        try Self.validate(response)
        // Periodically renew a potentially half-open connection before the
        // URLSession idle timer fires, even on a completely quiet bridge.
        let renewal = cancelAfter(BridgeTransport.renewal)
        defer { renewal.cancel() }
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            await connected()
            for try await line in bytes.lines {
                try Task.checkCancellation()
                if line.hasPrefix("data:") { await changed() }
            }
        } onCancel: {
            events.invalidateAndCancel()
        }
    }
}
