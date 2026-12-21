import AppIntents
import Foundation
import OSLog
import SwiftUI
import WidgetKit

// The primary widget has no configuration intent. Its first entry can be
// produced entirely from the confirmed state published by the menu bar app.
struct RoomBoard: TimelineEntry, Sendable {
    let date: Date
    let rows: [Room]
    let width: CGFloat
    let notice: String?
    let saved: Bool

    init(_ rooms: [Room], size: CGSize, capacity: Int, page: Int = 1,
         notice: String? = nil, saved: Bool = false, date: Date = .now) {
        self.date = date
        width = size.width
        self.saved = saved
        let offset = (min(1000, max(1, page)) - 1) * capacity
        rows = Array(rooms.dropFirst(offset).prefix(capacity))
        self.notice = rows.isEmpty
            ? (notice ?? (rooms.isEmpty ? "No rooms found in Hue." : "No rooms on this page. Choose another page."))
            : nil
    }
}

struct BoardRequest: Sendable {
    let size: CGSize
    let capacity: Int
    let page: Int

    init(_ context: TimelineProviderContext, page: Int = 1) {
        size = context.displaySize
        capacity = context.family == .systemLarge ? 4 : 2
        self.page = page
    }

    func board(_ rooms: [Room] = [], message: String? = nil, saved: Bool = false) -> RoomBoard {
        RoomBoard(rooms, size: size, capacity: capacity, page: page, notice: message, saved: saved)
    }

    var demo: RoomBoard { RoomBoard(PreviewRooms.all, size: size, capacity: capacity) }

    // Gallery and placeholder paths never open a socket.
    func snapshot() -> RoomBoard {
        do {
            guard let pairing = try Vault.read() else { return board(message: "Open Hue Widget to pair your bridge.") }
            guard let state = Vault.cachedRooms(for: pairing) else {
                return board(message: "Open Hue Widget to sync rooms.")
            }
            return board(state.rooms, saved: Date.now.timeIntervalSince(state.date) > 300)
        } catch {
            return board(message: "Cannot access the shared Keychain. Check signing in Xcode.")
        }
    }

    func timeline() async -> Timeline<RoomBoard> {
        let entry: RoomBoard
        do {
            if let pairing = try Vault.read() {
                let state = Vault.cachedRooms(for: pairing)
                let lastAction = UserDefaults.standard.object(forKey: "lastControl") as? Date ?? .distantPast
                let useLocal = state.map { Self.isFresh($0.date, after: lastAction, now: .now) } ?? false
                if useLocal, let state {
                    entry = board(state.rooms)
                } else {
                    do {
                        let rooms = try await Bridge(pairing).rooms()
                        try Task.checkCancellation()
                        // A response that crossed another write must not replace a newer snapshot.
                        let current = Vault.cachedRooms(for: pairing)
                        if current?.date == state?.date {
                            try? Vault.remember(rooms, for: pairing)
                            entry = board(rooms)
                        } else {
                            entry = board(current?.rooms ?? rooms)
                        }
                    } catch {
                        if let cached = Vault.cachedRooms(for: pairing), !cached.rooms.isEmpty {
                            entry = board(cached.rooms, saved: true)
                        } else {
                            entry = board(message: "Bridge unavailable. Open Hue Widget to reconnect.")
                        }
                    }
                }
            } else {
                entry = board(message: "Open Hue Widget to pair your bridge.")
            }
        } catch {
            entry = board(message: "Cannot access the shared Keychain. Check signing in Xcode.")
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

struct HomeProvider: TimelineProvider {
    func placeholder(in context: Context) -> RoomBoard { BoardRequest(context).demo }

    func getSnapshot(in context: Context, completion: @escaping (RoomBoard) -> Void) {
        let request = BoardRequest(context)
        completion(context.isPreview ? request.demo : request.snapshot())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RoomBoard>) -> Void) {
        let request = BoardRequest(context)
        Task { completion(await request.timeline()) }
    }
}

// Separate registration keeps the default widget independent of intent
// configuration while still allowing several independently configured pages.
struct ChooseRoomsPage: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Room page"
    @Parameter(title: "Page", default: 1) var number: Int
}

struct PageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RoomBoard { BoardRequest(context).demo }

    func snapshot(for configuration: ChooseRoomsPage, in context: Context) async -> RoomBoard {
        let request = BoardRequest(context, page: configuration.number)
        return context.isPreview ? request.demo : request.snapshot()
    }

    func timeline(for configuration: ChooseRoomsPage, in context: Context) async -> Timeline<RoomBoard> {
        await BoardRequest(context, page: configuration.number).timeline()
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

    static func command(_ value: Int) throws -> RoomCommand {
        guard (-1...100).contains(value) else { throw BridgeFailure(message: "Invalid brightness.") }
        return value == -1 ? .power(true) : .brightness(value)
    }

    func perform() async throws -> some IntentResult {
        guard let pairing = try Vault.read() else {
            throw BridgeFailure(message: "Pair your bridge in Hue Widget.")
        }
        let bridge = try Bridge(pairing)
        try await bridge.set(target, Self.command(value))
        UserDefaults.standard.set(Date.now, forKey: "lastControl")
        try? await Task.sleep(for: .milliseconds(700))
        HueWidgetIdentity.refreshBoards()
        return .result()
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
    let width: CGFloat

    var body: some View {
        let position = 7 + max(0, width - 14) * CGFloat(min(100, max(0, level))) / 100
        ZStack(alignment: .leading) {
            Capsule().foregroundStyle(level == 0 ? Color.white.opacity(0.10) : Color.black.opacity(0.22))
                .frame(height: 7)
            if level > 0 {
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.68)],
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: position, height: 7)
                Circle().fill(.white).frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.42), radius: 3, y: 2)
                    .offset(x: position - 7)
            }
            if let group {
                HStack(spacing: 0) {
                    ForEach(0..<11) { step in
                        Button(intent: SetRoomLight(group, step * 10)) {
                            Rectangle().fill(.white.opacity(0.001)).contentShape(Rectangle())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(step == 0 ? "Off" : "\(step * 10) percent")
                    }
                }
            }
        }.frame(height: 23)
    }
}

struct RoomTile: View {
    let room: Room
    let width: CGFloat
    let first: Bool
    let last: Bool
    let saved: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Link(destination: URL(string: "huewidget://panel")!.appendingPathComponent(room.id)) {
                    HStack(spacing: 12) {
                        Image(systemName: room.symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .frame(width: 30)
                        Text(verbatim: room.name)
                            .font(.system(size: 16, weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(room.isOn ? 0.32 : 0), radius: 2, y: 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain)
                if saved && first {
                    Text("Saved").font(.caption2).foregroundStyle(.white)
                }
                if let group = room.group {
                    Button(intent: SetRoomLight(group, room.isOn ? 0 : -1)) {
                        Capsule().fill(room.isOn ? Color.black.opacity(0.26) : Color.white.opacity(0.17))
                            .frame(width: 46, height: 28)
                            .overlay(alignment: room.isOn ? .trailing : .leading) {
                                Circle().fill(.white).frame(width: 22, height: 22)
                                    .shadow(color: .black.opacity(0.4), radius: 3, y: 2).padding(3)
                            }
                    }.buttonStyle(.plain)
                    .accessibilityLabel(room.isOn ? "Turn off" : "Turn on")
                } else {
                    Image(systemName: "lightbulb.slash").foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 3)
            Spacer(minLength: 0)
            BoardDimmer(group: room.group, level: room.level, width: max(15, width - 38))
        }
        .padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 3)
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
                    RoomTile(room: row, width: board.width, first: board.rows.first?.id == row.id,
                             last: board.rows.last?.id == row.id, saved: board.saved)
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
        RoomBoardView(board: board)
            .containerBackground(for: .widget) {
                Rectangle().fill(.thinMaterial).environment(\.colorScheme, .dark)
            }
    }
}

struct HomeRooms: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: HueWidgetIdentity.kind, provider: HomeProvider()) { board in
            RoomBoardHost(board: board)
        }
        // Interpolated Text here triggered a WidgetKit assertion on macOS 26.
        .configurationDisplayName("Hue Rooms · Home")
        .description("Control the first two or four rooms on your Hue Bridge.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct PagedRooms: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: HueWidgetIdentity.pages, intent: ChooseRoomsPage.self, provider: PageProvider()) { board in
            RoomBoardHost(board: board)
        }
        .configurationDisplayName("Hue Rooms · Pages")
        .description("Choose a page of rooms using Edit Widget.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

#if !HUE_RENDER_CHECK
@main
struct HueBoards: WidgetBundle {
    var body: some Widget {
        HomeRooms()
        PagedRooms()
    }
}
#endif
