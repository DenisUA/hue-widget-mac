import AppKit
import SwiftUI
import WidgetKit
#if SWIFT_PACKAGE
import HueCore
#else
import HueRooms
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
    @Published private(set) var roomIcons = RoomIconPreferences()
    @Published private(set) var roomIconError: String?
    @Published var host = ""
    @Published var paired = false
    @Published var busy = false
    @Published var error: String?
    @Published var focus: String?
    private var bridge: Bridge?
    private var pairing: Pairing?
    private var savedRooms: [Room]?
    private var lastPublished = Date.distantPast
    private var publishFailure: String?
    private var stream: Task<Void, Never>?
    private var sleeping = false
    private var refreshTask: Task<Void, Never>?
    private var followUpDelay: Int?
    private var writes: [String: Task<Void, Never>] = [:]
    private var pending: [String: RoomCommand] = [:]
    private var previous: [String: Int] = [:]
    private var revision = 0
    private var feedback = DimmerFeedback()
    private var widgetNeedsConfirmation = false
    private var lastReload = Date.distantPast
    private var scheduledReload: Task<Void, Never>?

    func restore() {
        if UserDefaults.standard.string(forKey: "lastWidgetVersion") != HueWidgetIdentity.version {
            WidgetCenter.shared.reloadAllTimelines()
            UserDefaults.standard.set(HueWidgetIdentity.version, forKey: "lastWidgetVersion")
        }
        do {
            if let pairing = try Vault.read() {
                connect(try Bridge(pairing), pairing: pairing)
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
            connect(client, pairing: pairing)
            rooms = initial
            saveForWidget(initial)
            HueWidgetIdentity.refreshBoards()
        } catch { self.error = error.localizedDescription }
    }

    private func reset() {
        revision += 1
        stopEvents()
        cancelRefresh()
        scheduledReload?.cancel()
        scheduledReload = nil
        writes.values.forEach { $0.cancel() }
        writes = [:]
        pending = [:]
        previous = [:]
        feedback = DimmerFeedback()
        widgetNeedsConfirmation = false
        rooms = []
        roomIcons = RoomIconPreferences()
        roomIconError = nil
        pairing = nil
        savedRooms = nil
        lastPublished = .distantPast
        publishFailure = nil
        bridge = nil
        paired = false
        error = nil
        host = ""
    }

    func forget() {
        do {
            try Vault.clear()
            reset()
            HueWidgetIdentity.refreshBoards()
        } catch { self.error = error.localizedDescription }
    }

    var roomsForIconSettings: [Room] {
        if !rooms.isEmpty { return rooms }
        guard let pairing else { return [] }
        return Vault.cachedRooms(for: pairing)?.rooms ?? []
    }

    func setRoomIcon(_ icon: RoomIcon?, roomID: String) {
        guard let pairing, roomsForIconSettings.contains(where: { $0.id == roomID }) else { return }
        var updated = roomIcons
        updated.set(icon, for: roomID)
        do {
            try Vault.saveRoomIcons(updated, for: pairing)
            roomIcons = updated
            roomIconError = nil
            HueWidgetIdentity.refreshBoards()
        } catch {
            roomIconError = error.localizedDescription
        }
    }

    private func saveForWidget(_ incoming: [Room]) {
        guard let pairing else { return }
        guard savedRooms != incoming || widgetNeedsConfirmation || Date.now.timeIntervalSince(lastPublished) > 90 else { return }
        do {
            try Vault.remember(incoming, for: pairing)
            savedRooms = incoming
            lastPublished = .now
            publishFailure = nil
        } catch { publishFailure = error.localizedDescription }
    }

    func widgetReport() async -> String {
        let version = HueWidgetIdentity.version
        var lines = ["Hue Light Widget " + version, "App rooms: " + String(rooms.count)]
        if let publishFailure { lines.append("Snapshot failed: " + publishFailure) }
        do {
            if let pairing {
                let count = Vault.cachedRooms(for: pairing)?.rooms.count ?? 0
                lines.append("Shared rooms: " + String(count))
            }
            if let entry = try Vault.widgetReceipt() {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "dd MMM HH:mm"
                let time = formatter.string(from: entry.date)
                lines.append("Last widget version: " + entry.version + (entry.version == version ? "" : " (out of date)"))
                lines.append("Last widget entry: " + entry.status + " · " + String(entry.count) + " rooms · " + time)
            } else {
                lines.append("No widget entry recorded for this build.")
            }
        } catch { lines.append(error.localizedDescription) }
        let registered: String = await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let widgets):
                    let count = widgets.filter { $0.kind == HueWidgetIdentity.kind }.count
                    continuation.resume(returning: "Installed widgets: " + String(count))
                case .failure:
                    continuation.resume(returning: "Could not read installed widgets.")
                }
            }
        }
        lines.append(registered)
        return lines.joined(separator: "\n")
    }

    func refreshWidget() {
        widgetNeedsConfirmation = true
        refresh()
        HueWidgetIdentity.refreshBoards()
    }

    private func connect(_ client: Bridge, pairing: Pairing) {
        reset()
        self.pairing = pairing
        do {
            roomIcons = try Vault.roomIcons(for: pairing)
        } catch { roomIconError = error.localizedDescription }
        self.host = pairing.host
        paired = true
        bridge = client
        refresh()
        startEvents(client)
    }

    func stopEvents() {
        stream?.cancel()
        stream = nil
    }

    func willSleep() {
        sleeping = true
        stopEvents()
        cancelRefresh()
    }

    func didWake() {
        sleeping = false
        guard let bridge else { return }
        refresh()
        startEvents(bridge)
    }

    private func startEvents(_ client: Bridge) {
        stopEvents()
        guard !sleeping else { return }
        stream = Task { [weak self] in
            var retry = EventRetry()
            var reconnecting = false
            while !Task.isCancelled {
                let started = ContinuousClock.now
                let resync = reconnecting
                do {
                    try await client.listen(connected: { [weak self] in
                        // Read changes missed during the gap, even if no new event arrives.
                        if resync { await self?.event(from: client) }
                    }) { [weak self] in
                        await self?.event(from: client)
                    }
                } catch {
                    if Task.isCancelled { return }
                    if EventRetry.requiresPolling(error) {
                        // Do not keep retrying a rejected TLS stream. Use only
                        // the standard pinned room API until the next wake/restart.
                        while !Task.isCancelled {
                            do { try await Task.sleep(for: .seconds(30)) } catch { return }
                            guard let self, self.bridge === client, !Task.isCancelled else { return }
                            self.refresh()
                        }
                        return
                    }
                }
                guard !Task.isCancelled else { return }
                reconnecting = true
                let delay = retry.next(after: started.duration(to: .now))
                do { try await Task.sleep(for: delay) } catch { return }
            }
        }
    }

    private func event(from client: Bridge) {
        guard !Task.isCancelled, !sleeping, bridge === client, writes.isEmpty else { return }
        refresh(after: 250)
    }

    private func cancelRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
        followUpDelay = nil
    }

    func refresh(after delay: Int = 0) {
        guard !sleeping, let bridge, writes.isEmpty else { return }
        // Events can arrive while a GET is still reading. Let it finish and
        // coalesce all new requests into one follow-up instead of resetting TCP.
        guard refreshTask == nil else {
            followUpDelay = min(followUpDelay ?? delay, delay)
            return
        }
        let version = revision
        refreshTask = Task {
            defer {
                if !Task.isCancelled {
                    refreshTask = nil
                    if let delay = followUpDelay {
                        followUpDelay = nil
                        refresh(after: delay)
                    }
                }
            }
            do {
                if delay > 0 { try await Task.sleep(for: .milliseconds(delay)) }
                guard !Task.isCancelled, version == revision else { return }
                // Events received during the delay are covered by this read.
                followUpDelay = nil
                let incoming = try await bridge.rooms()
                guard !Task.isCancelled, version == revision else { return }
                let result = feedback.reconcile(incoming)
                let changed = rooms != result.rooms || error != nil
                if changed { rooms = result.rooms }
                error = nil
                if result.retry {
                    // Ignore an old reading during the transition. Never cache
                    // an unconfirmed level or ask the widget to fetch it.
                    widgetNeedsConfirmation = true
                    refresh(after: 400)
                    return
                }
                saveForWidget(incoming)
                if changed || widgetNeedsConfirmation { requestReload() }
                widgetNeedsConfirmation = false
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
            HueWidgetIdentity.refreshBoards()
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
        // The revision check discards earlier reads without aborting a busy socket.
        revision += 1
        pending[group] = command
        guard writes[group] == nil else { return }
        // Keep one request in flight per room and always flush the last drag value.
        writes[group] = Task {
            while let outgoing = pending.removeValue(forKey: group) {
                guard !Task.isCancelled else { return }
                do {
                    try await bridge.set(group, outgoing)
                    guard !Task.isCancelled else { return }
                    feedback.acknowledged(outgoing, group: group)
                    widgetNeedsConfirmation = true
                } catch {
                    if Task.isCancelled { return }
                    feedback.cancel(group)
                    self.error = error.localizedDescription
                    // If another drag sample arrived during the failed write,
                    // send the newest value rather than discarding it.
                    if pending[group] == nil { break }
                }
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
            }
            writes[group] = nil
            if writes.isEmpty { refresh(after: 450) }
        }
    }
}
