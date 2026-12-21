import AppIntents
import OSLog
import Foundation
import WidgetKit
import SwiftUI

struct ChangeRoom: AppIntent {
    static var title: LocalizedStringResource = "Change room light"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Group") var group: String
    @Parameter(title: "Level") var level: Int

    init() {}
    init(_ group: String?, _ level: Int) {
        self.group = group ?? ""
        self.level = level
    }

    func perform() async throws -> some IntentResult {
        guard let pairing = try Vault.read() else {
            throw BridgeFailure(message: "Open Hue Widget to pair your bridge.")
        }
        let bridge = try Bridge(pairing)
        let command: RoomCommand = level < 0 ? .power(true) : .brightness(level)
        try await bridge.set(group, command)
        // WidgetKit requests a new timeline after this intent. Bypass any
        // snapshot taken before the write while the lamps finish transitioning.
        UserDefaults.standard.set(Date.now, forKey: "lastWidgetWrite")
        try? await Task.sleep(for: .milliseconds(750))
        WidgetCenter.shared.reloadTimelines(ofKind: HueWidgetIdentity.kind)
        return .result()
    }
}

struct RoomPage: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Hue rooms"
    @Parameter(title: "Page", default: 1) var page: Int
}

struct Snapshot: TimelineEntry {
    let date: Date
    let rooms: [Room]
    var message: String? = nil
    var savedAt: Date? = nil
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Snapshot {
        Snapshot(date: .now, rooms: Array(PreviewRooms.all.prefix(context.family == .systemMedium ? 2 : 4)))
    }

    func snapshot(for configuration: RoomPage, in context: Context) async -> Snapshot {
        if context.isPreview { return placeholder(in: context) }
        return await load(configuration, context, snapshot: true)
    }

    func timeline(for configuration: RoomPage, in context: Context) async -> Timeline<Snapshot> {
        let current = await load(configuration, context)
        let retry = current.savedAt != nil || current.message != nil
        let status = current.message != nil ? "error" : (current.savedAt == nil ? "current" : "saved")
        let log = Logger(subsystem: "HueWidget", category: "Timeline")
        log.notice("Hue Rooms \(HueWidgetIdentity.version, privacy: .public) state=\(status, privacy: .public) count=\(current.rooms.count, privacy: .public)")
        return Timeline(entries: [current], policy: .after(.now.addingTimeInterval(retry ? 300 : 900)))
    }

    private func load(_ configuration: RoomPage, _ context: Context, snapshot: Bool = false) async -> Snapshot {
        let count = context.family == .systemMedium ? 2 : 4
        func page(_ rooms: [Room], savedAt: Date? = nil) -> Snapshot {
            let index = min(max(1, configuration.page), 1000) - 1
            let selected = Array(rooms.dropFirst(index * count).prefix(count))
            let empty = rooms.isEmpty ? "No rooms reported by Hue." : "No rooms on this page. Edit the widget."
            return Snapshot(date: .now, rooms: selected,
                            message: selected.isEmpty ? empty : nil, savedAt: savedAt)
        }
        do {
            guard let pairing = try Vault.read() else {
                return Snapshot(date: .now, rooms: [], message: "Open Hue Widget to pair your bridge.")
            }
            let backup = Vault.cachedRooms(for: pairing)
            let write = UserDefaults.standard.object(forKey: "lastWidgetWrite") as? Date ?? .distantPast
            if let backup, !backup.rooms.isEmpty, backup.date > write {
                // A reload immediately after an app refresh already has a
                // confirmed reading. Avoid waiting on a second network trip.
                if (0...3).contains(Date.now.timeIntervalSince(backup.date)) { return page(backup.rooms) }
                if snapshot { return page(backup.rooms, savedAt: backup.date) }
            }
            do {
                let rooms = try await Bridge(pairing).rooms()
                return page(rooms)
            } catch {
                if let backup = Vault.cachedRooms(for: pairing), !backup.rooms.isEmpty {
                    return page(backup.rooms, savedAt: backup.date)
                }
                let message: String
                if EventRetry.requiresPolling(error) {
                    message = "Bridge certificate not verified. Check the bridge address in Hue Widget."
                } else if let failure = error as? BridgeFailure {
                    message = failure.message
                } else {
                    message = "Bridge unavailable. Check Wi-Fi or VPN, then open Hue Widget."
                }
                return Snapshot(date: .now, rooms: [], message: message)
            }
        } catch {
            return Snapshot(date: .now, rooms: [], message: "Cannot read the Hue Keychain. Check signing for both targets.")
        }
    }
}

// Keep the archived widget tree native to SwiftUI, including the gradient.
// No image provider or container-dependent corner calculation is required.
struct WidgetCardSurface: View {
    let room: Room
    let topEdge: Bool
    let bottomEdge: Bool

    var body: some View {
        ZStack {
            if room.isOn {
                let colors = RGB.softenedGradient(room.palette).map {
                    Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue)
                }
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.black.opacity(0.06), .black.opacity(0.52)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Color.white.opacity(0.055)
            }
        }
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: topEdge ? 19 : 13,
            bottomLeadingRadius: bottomEdge ? 19 : 13,
            bottomTrailingRadius: bottomEdge ? 19 : 13,
            topTrailingRadius: topEdge ? 19 : 13,
            style: .continuous))
    }
}

struct WidgetCard: View {
    let room: Room
    let savedAt: Date?
    let topEdge: Bool
    let bottomEdge: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Link(destination: URL(string: "huewidget://panel")!.appendingPathComponent(room.id)) {
                    RoomName(room: room)
                }.buttonStyle(.plain)
                if let savedAt, topEdge {
                    VStack(spacing: 0) {
                        Text("Saved")
                        Text(savedAt, style: .relative)
                    }.font(.caption2).foregroundStyle(room.ink).lineLimit(1)
                        .accessibilityLabel("Last known state")
                        .accessibilityValue(Text(savedAt, style: .relative))
                }
                Button(intent: ChangeRoom(room.group, room.isOn ? 0 : -1)) {
                    PowerSwitch(on: room.isOn)
                }
                .buttonStyle(.plain).disabled(room.group == nil)
                .accessibilityLabel("Turn \(room.name) \(room.isOn ? "off" : "on")")
            }.padding(.horizontal, 4)
            Spacer(minLength: 0)
            // WidgetKit routes individual button actions, not continuous drags.
            // The painted track spans the same 11 equal hit areas, with no gaps.
            HStack(spacing: 0) {
                ForEach(0...10, id: \.self) { step in
                    Button(intent: ChangeRoom(room.group, step * 10)) {
                        Color.black.opacity(0.001).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(room.group == nil)
                    .accessibilityLabel("\(room.name) \(step * 10) percent")
                }
            }
            .frame(height: 23)
            .background { Track(level: room.level) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 3)
        .background { WidgetCardSurface(room: room, topEdge: topEdge, bottomEdge: bottomEdge) }
    }
}

struct RoomsLayout: View {
    let entry: Snapshot
    let count: Int

    var body: some View {
        VStack(spacing: 7) {
            if entry.rooms.isEmpty {
                Link(destination: URL(string: "huewidget://settings")!) {
                    Label(entry.message ?? "Open Hue Widget to refresh rooms.", systemImage: "lightbulb")
                        .font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }.buttonStyle(.plain)
            } else {
                ForEach(entry.rooms.prefix(count)) { room in
                    WidgetCard(room: room, savedAt: entry.savedAt,
                               topEdge: room.id == entry.rooms.first?.id,
                               bottomEdge: room.id == entry.rooms.prefix(count).last?.id)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

struct WidgetContent: View {
    let entry: Snapshot
    @Environment(\.widgetFamily) var family

    var body: some View {
        RoomsLayout(entry: entry, count: family == .systemMedium ? 2 : 4)
            .containerBackground(for: .widget) {
                Color(nsColor: .windowBackgroundColor).opacity(0.88)
                    .environment(\.colorScheme, .dark)
            }
    }
}

#if !HUE_RENDER_CHECK
@main
struct HueRoomsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: HueWidgetIdentity.kind, intent: RoomPage.self, provider: Provider()) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName(Text("Hue Rooms \(HueWidgetIdentity.version)"))
        .description(Text("Version \(HueWidgetIdentity.version). Click a brightness level, toggle a room or open its smooth dimmer."))
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
#endif
