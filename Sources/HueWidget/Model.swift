import AppKit
import SwiftUI
import WidgetKit
#if SWIFT_PACKAGE
import HueCore
#endif

final class Discovery: NSObject, NetServiceBrowserDelegate, NetServiceDelegate, ObservableObject {
    @Published var hosts: [String] = []
    private let browser = NetServiceBrowser()
    private var resolving = [NetService]()

    func start() {
        stop()
        hosts = []
        browser.delegate = self
        browser.searchForServices(ofType: "_hue._tcp.", inDomain: "local.")
    }

    func stop() {
        browser.stop()
        resolving.forEach { $0.stop() }
        resolving.removeAll()
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        resolving.append(service)
        service.delegate = self
        service.resolve(withTimeout: 5)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        for data in sender.addresses ?? [] where data.count >= MemoryLayout<sockaddr_in>.size {
            var addr = data.withUnsafeBytes { $0.loadUnaligned(as: sockaddr_in.self) }
            guard addr.sin_family == AF_INET else { continue }
            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &addr.sin_addr, &buf, socklen_t(buf.count)) != nil else { continue }
            let host = String(cString: buf)
            if Pairing.validHost(host), !hosts.contains(host) { hosts.append(host) }
        }
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var rooms: [Room] = []
    @Published var host = ""
    @Published var paired = false
    @Published var busy = false
    @Published var error: String?
    @Published var focus: String?
    private var bridge: Bridge?
    private var stream: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var writes: [String: Task<Void, Never>] = [:]
    private var pending: [String: RoomCommand] = [:]
    private var previous: [String: Int] = [:]
    private var revision = 0
    private var lastReload = Date.distantPast
    private var scheduledReload: Task<Void, Never>?

    func restore() {
        if UserDefaults.standard.string(forKey: "lastWidgetVersion") != HueWidgetIdentity.version {
            WidgetCenter.shared.reloadAllTimelines()
            UserDefaults.standard.set(HueWidgetIdentity.version, forKey: "lastWidgetVersion")
        }
        do {
            if let pairing = try Vault.read() {
                connect(try Bridge(pairing), host: pairing.host)
            }
        } catch { self.error = error.localizedDescription }
    }

    func configure(_ input: String, moving: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let ip = input.trimmingCharacters(in: .whitespacesAndNewlines)
            let pairing: Pairing
            if moving, let current = try Vault.read() {
                pairing = try current.moved(to: ip)
            } else {
                pairing = try await Bridge.pair(ip: ip)
            }
            let client = try Bridge(pairing)
            let initial = try await client.rooms()
            try Vault.save(pairing)
            connect(client, host: ip)
            rooms = initial
            WidgetCenter.shared.reloadTimelines(ofKind: HueWidgetIdentity.kind)
        } catch { self.error = error.localizedDescription }
    }

    private func reset() {
        revision += 1
        stream?.cancel()
        refreshTask?.cancel()
        scheduledReload?.cancel()
        scheduledReload = nil
        writes.values.forEach { $0.cancel() }
        writes = [:]
        pending = [:]
        previous = [:]
        rooms = []
        bridge = nil
        paired = false
        error = nil
        host = ""
    }

    func forget() {
        do {
            try Vault.clear()
            reset()
            WidgetCenter.shared.reloadTimelines(ofKind: HueWidgetIdentity.kind)
        } catch { self.error = error.localizedDescription }
    }

    private func connect(_ client: Bridge, host: String) {
        reset()
        self.host = host
        paired = true
        bridge = client
        refresh()
        stream = Task {
            var delay = 2
            while !Task.isCancelled {
                do {
                    try await client.listen { [weak self] in
                        await self?.event()
                    }
                } catch { /* Retry after sleep, Wi-Fi changes, or a VPN reconnect. */ }
                if Task.isCancelled { return }
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { return }
                delay = min(30, delay * 2)
                refresh()
            }
        }
    }

    private func event() {
        if writes.isEmpty { refresh(after: 250) }
    }

    func refresh(after delay: Int = 0) {
        guard let bridge, writes.isEmpty else { return }
        refreshTask?.cancel()
        let version = revision
        refreshTask = Task {
            do {
                if delay > 0 { try await Task.sleep(for: .milliseconds(delay)) }
                let incoming = try await bridge.rooms()
                guard !Task.isCancelled, version == revision else { return }
                if rooms != incoming || error != nil {
                    rooms = incoming
                    requestReload()
                }
                error = nil
            } catch {
                if !Task.isCancelled, version == revision { self.error = error.localizedDescription }
            }
        }
    }

    private func requestReload() {
        guard scheduledReload == nil else { return }
        let wait = max(0, 12 - Date().timeIntervalSince(lastReload))
        scheduledReload = Task {
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadTimelines(ofKind: HueWidgetIdentity.kind)
            lastReload = Date()
            scheduledReload = nil
        }
    }

    func change(_ room: Room, to command: RoomCommand) {
        guard let bridge, let group = room.group,
              let index = rooms.firstIndex(where: { $0.id == room.id }) else { return }
        let before = rooms[index].level
        let next: Int
        switch command {
        case .power(let on): next = on ? (previous[group] ?? 100) : 0
        case .brightness(let value): next = min(100, max(0, value))
        }
        guard before != next else { return }
        if before > 0 { previous[group] = before }
        rooms[index].level = next
        refreshTask?.cancel()
        revision += 1
        pending[group] = command
        guard writes[group] == nil else { return }
        // Keep one request in flight per room and always flush the last drag value.
        writes[group] = Task {
            while let outgoing = pending.removeValue(forKey: group) {
                guard !Task.isCancelled else { return }
                do { try await bridge.set(group, outgoing) }
                catch {
                    if Task.isCancelled { return }
                    self.error = error.localizedDescription
                    pending[group] = nil
                    break
                }
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
            }
            writes[group] = nil
            if writes.isEmpty { refresh(after: 450) }
        }
    }
}
