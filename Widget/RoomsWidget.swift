import AppIntents
import Foundation
import HueRooms
import OSLog
import SwiftUI
import WidgetKit

struct RoomBoard: TimelineEntry, Sendable {
    let date: Date
    let rows: [Room]
    let notice: String?
    let saved: Bool
    let isPreview: Bool
    var icons = RoomIconPreferences()

    init(_ rooms: [Room], capacity: Int, page: Int = 1, selectedIDs: [String] = [],
         notice: String? = nil, saved: Bool = false, date: Date = .now, isPreview: Bool = false) {
        self.date = date
        self.saved = saved
        self.isPreview = isPreview
        if selectedIDs.isEmpty {
            let offset = (min(1000, max(1, page)) - 1) * capacity
            rows = Array(rooms.dropFirst(offset).prefix(capacity))
        } else {
            // Use current room data in picker order, never an old name or light group.
            var seen = Set<String>()
            let selected = selectedIDs.filter { seen.insert($0).inserted }
            rows = Array(selected.compactMap { id in rooms.first { $0.id == id } }.prefix(capacity))
        }
        if !rows.isEmpty {
            self.notice = nil
        } else if let notice {
            self.notice = notice
        } else if rooms.isEmpty {
            self.notice = "No rooms found in Hue."
        } else {
            self.notice = selectedIDs.isEmpty
                ? "No rooms on this page. Choose another page in Edit Widget."
                : "Selected rooms are unavailable. Choose rooms in Edit Widget."
        }
    }
}

struct BoardRequest: Sendable {
    let capacity: Int
    let page: Int
    let selectedIDs: [String]

    init(_ context: TimelineProviderContext, configuration: ChooseRoomsPage? = nil) {
        capacity = context.family == .systemLarge ? 4 : 2
        page = configuration?.number ?? 1
        selectedIDs = configuration?.rooms?.map(\.id) ?? []
    }

    func board(_ rooms: [Room] = [], message: String? = nil, saved: Bool = false) -> RoomBoard {
        RoomBoard(rooms, capacity: capacity, page: page,
                  selectedIDs: selectedIDs, notice: message, saved: saved)
    }

    var demo: RoomBoard { Self.galleryBoard(capacity: capacity) }

    static func galleryBoard(capacity: Int) -> RoomBoard {
        RoomBoard(PreviewRooms.all, capacity: capacity, isPreview: true)
    }

    // Gallery and placeholder paths never open a socket.
    func snapshot() -> RoomBoard {
        do {
            guard let pairing = try Vault.read() else { return board(message: "Open Hue Light Widget to pair your bridge.") }
            guard let state = Vault.cachedRooms(for: pairing) else {
                return board(message: "Open Hue Light Widget to sync rooms.")
            }
            var result = board(state.rooms, saved: Date.now.timeIntervalSince(state.date) > 300)
            result.icons = (try? Vault.roomIcons(for: pairing)) ?? RoomIconPreferences()
            return result
        } catch {
            return board(message: "Cannot access the shared Keychain. Check signing in Xcode.")
        }
    }

    func timeline() async -> Timeline<RoomBoard> {
        var entry: RoomBoard
        var loadedPairing: Pairing?
        do {
            if let pairing = try Vault.read() {
                loadedPairing = pairing
                let state = Vault.cachedRooms(for: pairing)
                let lastAction = UserDefaults.standard.object(forKey: "lastControl") as? Date ?? .distantPast
                let useLocal = state.map { Self.isFresh($0.date, after: lastAction, now: .now) } ?? false
                if useLocal, let state {
                    entry = board(state.rooms)
                } else {
                    do {
                        let rooms = try await WidgetConnection.shared.rooms(for: pairing)
                        try Task.checkCancellation()
                        // A response that crossed another write must not replace a newer snapshot.
                        let current = Vault.cachedRooms(for: pairing)
                        if current?.date == state?.date {
                            let latest = UserDefaults.standard.object(forKey: "lastControl") as? Date ?? .distantPast
                            if latest == lastAction, Date.now.timeIntervalSince(latest) >= 2 {
                                try? Vault.remember(rooms, for: pairing)
                            }
                            entry = board(rooms)
                        } else {
                            entry = board(current?.rooms ?? rooms)
                        }
                    } catch {
                        if let cached = Vault.cachedRooms(for: pairing), !cached.rooms.isEmpty {
                            entry = board(cached.rooms, saved: true)
                        } else {
                            entry = board(message: "Bridge unavailable. Open Hue Light Widget to reconnect.")
                        }
                    }
                }
            } else {
                entry = board(message: "Open Hue Light Widget to pair your bridge.")
            }
        } catch {
            entry = board(message: "Cannot access the shared Keychain. Check signing in Xcode.")
        }
        // A timeline can finish after a later tap, even in a new extension process.
        // Overlay only acknowledged levels, without writing estimates to the shared cache.
        if !entry.rows.isEmpty {
            let rows = entry.rows.map { room -> Room in
                var row = room
                if let group = room.group, let value = RecentTap.level(group) {
                    row.level = value
                }
                return row
            }
            entry = RoomBoard(rows, capacity: capacity, saved: entry.saved)
        }
        // Read appearance after the network read so a concurrent icon change is not lost.
        if let pairing = loadedPairing {
            entry.icons = (try? Vault.roomIcons(for: pairing)) ?? RoomIconPreferences()
        }
        let status = entry.notice != nil ? "Setup" : (entry.saved ? "Saved" : "Ready")
        let receipt = WidgetReceipt(version: HueWidgetIdentity.version, count: entry.rows.count, status: status)
        try? Vault.recordWidget(receipt)
        Logger(subsystem: "HueWidget", category: "Board").notice("Board \(receipt.version, privacy: .public) \(status, privacy: .public) rows=\(receipt.count, privacy: .public)")
        return Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(300)))
    }

    static func isFresh(_ date: Date, after write: Date, now: Date) -> Bool {
        date > write && (0...120).contains(now.timeIntervalSince(date))
    }
}

struct PageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RoomBoard { BoardRequest(context).demo }

    func snapshot(for configuration: ChooseRoomsPage, in context: Context) async -> RoomBoard {
        let request = BoardRequest(context, configuration: configuration)
        if context.isPreview {
            Logger(subsystem: "HueWidget", category: "Board").notice("Gallery \(HueWidgetIdentity.version, privacy: .public) rows=\(request.capacity, privacy: .public)")
            return request.demo
        }
        return request.snapshot()
    }

    func timeline(for configuration: ChooseRoomsPage, in context: Context) async -> Timeline<RoomBoard> {
        await BoardRequest(context, configuration: configuration).timeline()
    }
}

struct SetRoomLight: AppIntent {
    static var title: LocalizedStringResource = "Set room light"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Room group") var target: String
    @Parameter(title: "Brightness") var value: Int

    init() {}
    init(_ target: String, _ value: Int) {
        self.target = target
        self.value = value
    }

    static func toggleValue(isOn: Bool) -> Int { isOn ? 0 : -1 }

    static func command(_ value: Int) throws -> RoomCommand {
        guard (-1...100).contains(value) else { throw BridgeFailure(message: "Invalid brightness.") }
        return value == -1 ? .power(true) : .brightness(value)
    }

    func perform() async throws -> some IntentResult {
        try await WidgetConnection.shared.send(.set(Self.command(value)), to: target)
        return .result()
    }
}

struct StepRoomLight: AppIntent {
    static var title: LocalizedStringResource = "Adjust room brightness"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Room group") var target: String
    @Parameter(title: "Increase") var increasing: Bool

    init() {}
    init(_ target: String, increasing: Bool) {
        self.target = target
        self.increasing = increasing
    }

    static func command(level: Int, increasing: Bool) -> RoomCommand? {
        let next = BrightnessSteps.adjusted(level, increasing: increasing)
        return next == level ? nil : .brightness(next)
    }

    func perform() async throws -> some IntentResult {
        try await WidgetConnection.shared.send(.step(increasing), to: target)
        return .result()
    }
}

private enum RecentTap {
    static func level(_ group: String) -> Int? {
        guard let record = UserDefaults.standard.dictionary(forKey: "tap." + group),
              let date = record["date"] as? Date,
              (0..<2).contains(Date.now.timeIntervalSince(date)) else { return nil }
        return record["level"] as? Int
    }

    static func record(_ command: RoomCommand, group: String) {
        let key = "tap." + group
        let defaults = UserDefaults.standard
        let now = Date.now
        switch command {
        case .brightness(let value):
            defaults.set(["level": value, "date": now] as [String: Any], forKey: key)
        case .power:
            defaults.removeObject(forKey: key)
        }
        defaults.set(now, forKey: "lastControl")
    }
}

private actor WidgetConnection {
    static let shared = WidgetConnection()
    enum Action { case set(RoomCommand), step(Bool) }
    private var connection: (pairing: Pairing, bridge: Bridge)?
    private var queue: Task<Void, Error>?

    private func client(_ pairing: Pairing) throws -> Bridge {
        if let connection, connection.pairing == pairing { return connection.bridge }
        let bridge = try Bridge(pairing)
        connection = (pairing, bridge)
        return bridge
    }

    func rooms(for pairing: Pairing) async throws -> [Room] {
        try await client(pairing).rooms()
    }

    func send(_ action: Action, to group: String) async throws {
        guard let pairing = try Vault.read() else {
            throw BridgeFailure(message: "Pair your bridge in Hue Light Widget.")
        }
        // Actor methods are reentrant at await. Chain the writes so that rapid
        // taps cannot read the same starting level or arrive out of order.
        let previous = queue
        let task = Task {
            _ = await previous?.result
            guard try Vault.read() == pairing else {
                throw BridgeFailure(message: "Hue Bridge pairing changed. Refresh the widget.")
            }
            try await apply(action, to: group, pairing: pairing)
        }
        queue = task
        try await task.value
        // WidgetKit requests a timeline when perform() returns. Avoid a second
        // delayed reload for each tap, which could replay intermediate states.
    }

    private func apply(_ action: Action, to group: String, pairing: Pairing) async throws {
        let bridge = try client(pairing)
        let command: RoomCommand
        switch action {
        case .set(let absolute):
            command = absolute
        case .step(let increasing):
            let level: Int
            if let recent = RecentTap.level(group) {
                level = recent
            } else {
                // Use the actual room state even if WidgetKit is showing an old entry.
                let rooms = try await bridge.rooms()
                guard let room = rooms.first(where: { $0.group == group }) else {
                    throw BridgeFailure(message: "Room unavailable. Refresh the widget.")
                }
                level = room.level
            }
            guard let next = StepRoomLight.command(level: level, increasing: increasing) else { return }
            command = next
        }
        let log = Logger(subsystem: "HueWidget", category: "Control")
        do {
            try await bridge.set(group, command)
            log.notice("Widget \(HueWidgetIdentity.version, privacy: .public) command acknowledged")
        } catch {
            log.error("Widget \(HueWidgetIdentity.version, privacy: .public) command failed: \(error.localizedDescription, privacy: .private)")
            throw error
        }
        if connection?.bridge === bridge {
            RecentTap.record(command, group: group)
        }
    }
}

// A row is painted by native shapes and text. There are no remote images,
// nested geometry readers, or network reads in the view hierarchy.
struct TilePaint: View {
    let room: Room
    let first: Bool
    let last: Bool

    private var field: some View {
        ZStack {
            if room.isOn {
                let palette = RGB.softenedGradient(room.palette)
                let colors = palette.enumerated().compactMap { index, color -> Color? in
                    guard index.isMultiple(of: 4) || index == palette.count - 1 else { return nil }
                    return Color(.sRGB, red: color.red, green: color.green, blue: color.blue)
                }
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
                LinearGradient(stops: [
                    .init(color: .white.opacity(0.13), location: 0),
                    .init(color: .black.opacity(0.26), location: 0.36),
                    .init(color: .black.opacity(0.54), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            } else {
                Rectangle().fill(.fill.quaternary)
            }
        }
    }

    @ViewBuilder var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            field.clipShape(ConcentricRectangle(
                uniformTopCorners: first ? .concentric(minimum: .fixed(19)) : .fixed(13),
                uniformBottomCorners: last ? .concentric(minimum: .fixed(19)) : .fixed(13)))
        } else {
            legacy
        }
        #else
        legacy
        #endif
    }

    private var legacy: some View {
        field.clipShape(UnevenRoundedRectangle(
            topLeadingRadius: first ? 19 : 13, bottomLeadingRadius: last ? 19 : 13,
            bottomTrailingRadius: last ? 19 : 13, topTrailingRadius: first ? 19 : 13,
            style: .continuous))
    }
}

struct BoardDimmer: View {
    let group: String?
    let level: Int
    var isPreview = false

    var body: some View {
        HStack(spacing: 5) {
            step(increasing: false)
            HStack(spacing: 0) {
                ForEach(0..<10) { index in
                    let value = (index + 1) * 10
                    let lit = index < BrightnessSteps.filled(level)
                    let color = lit ? Color.white : (level == 0 ? Color.white.opacity(0.16) : Color.black.opacity(0.22))
                    let dash = RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color)
                        .frame(height: 5)
                        .padding(.horizontal, 1.6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    if let group, !isPreview {
                        Button(intent: SetRoomLight(group, value)) { dash }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Set brightness to \(value) percent")
                    } else {
                        dash.accessibilityHidden(true)
                    }
                }
            }
            step(increasing: true)
        }
        .frame(height: 28)
    }

    @ViewBuilder
    private func step(increasing: Bool) -> some View {
        let icon = Image(systemName: increasing ? "plus" : "minus")
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
        if let group, !isPreview {
            Button(intent: StepRoomLight(group, increasing: increasing)) { icon }
                .buttonStyle(.plain)
                .accessibilityLabel(increasing ? "Brighten by 10 percent" : "Dim by 10 percent")
        } else {
            icon.opacity(isPreview ? 1 : 0.34).accessibilityHidden(true)
        }
    }
}

struct RoomTile: View {
    let room: Room
    let first: Bool
    let last: Bool
    let saved: Bool
    var isPreview = false
    var customIcon: String? = nil

    private var titleLabel: some View {
        HStack(spacing: 12) {
            Image(systemName: customIcon ?? room.symbol)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 30)
            Text(verbatim: room.name)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(room.isOn ? 0.32 : 0), radius: 2, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var switchLabel: some View {
        Capsule().fill(room.isOn ? Color.black.opacity(0.26) : Color.white.opacity(0.17))
            .frame(width: 46, height: 28)
            .overlay(alignment: room.isOn ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 2).padding(3)
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if isPreview {
                    titleLabel
                } else {
                    Link(destination: URL(string: "huewidget://panel")!.appendingPathComponent(room.id)) {
                        titleLabel
                    }.buttonStyle(.plain)
                }
                if saved && first {
                    Text("Saved").font(.caption2).foregroundStyle(.white)
                }
                if isPreview {
                    switchLabel
                } else if let group = room.group {
                    Button(intent: SetRoomLight(group, SetRoomLight.toggleValue(isOn: room.isOn))) {
                        switchLabel
                    }.buttonStyle(.plain)
                    .accessibilityLabel(room.isOn ? "Turn off" : "Turn on")
                } else {
                    Image(systemName: "lightbulb.slash").foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 3)
            Spacer(minLength: 0)
            BoardDimmer(group: room.group, level: room.level, isPreview: isPreview)
        }
        .padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { TilePaint(room: room, first: first, last: last) }
    }
}

struct RoomBoardView: View {
    let board: RoomBoard
    var body: some View {
        VStack(spacing: 7) {
            if let notice = board.notice {
                Image(systemName: "lightbulb").font(.title)
                Text(verbatim: notice).font(.headline).multilineTextAlignment(.center)
                Link("Open Settings", destination: URL(string: "huewidget://settings")!)
            } else {
                ForEach(board.rows) { row in
                    RoomTile(room: row, first: board.rows.first?.id == row.id,
                             last: board.rows.last?.id == row.id, saved: board.saved,
                             isPreview: board.isPreview, customIcon: board.icons.symbol(for: row))
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

struct RoomBoardHost: View {
    let board: RoomBoard

    var body: some View {
        Group {
            if board.isPreview {
                RoomBoardView(board: board).unredacted()
            } else {
                RoomBoardView(board: board)
            }
        }
            .containerBackground(for: .widget) {
                Rectangle().fill(.thinMaterial).environment(\.colorScheme, .dark)
            }
    }
}

#if !HUE_RENDER_CHECK
@main
#endif
struct HueRoomsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: HueWidgetIdentity.kind, intent: ChooseRoomsPage.self, provider: PageProvider()) { board in
            RoomBoardHost(board: board)
        }
        // Keep the gallery title literal. Interpolated Text crashed WidgetKit on macOS 26.
        .configurationDisplayName("Hue Rooms")
        .description("Show a page of rooms or pick individual rooms in Edit Widget.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
