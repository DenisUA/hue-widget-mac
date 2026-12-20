import AppIntents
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
        try? await Task.sleep(for: .milliseconds(450))
        WidgetCenter.shared.reloadTimelines(ofKind: "HueRooms")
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
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Snapshot {
        Snapshot(date: .now, rooms: PreviewRooms.all)
    }

    func snapshot(for configuration: RoomPage, in context: Context) async -> Snapshot {
        if context.isPreview { return placeholder(in: context) }
        return await load(configuration, context)
    }

    func timeline(for configuration: RoomPage, in context: Context) async -> Timeline<Snapshot> {
        let current = await load(configuration, context)
        return Timeline(entries: [current], policy: .after(.now.addingTimeInterval(900)))
    }

    private func load(_ configuration: RoomPage, _ context: Context) async -> Snapshot {
        do {
            guard let pairing = try Vault.read() else {
                return Snapshot(date: .now, rooms: [], message: "Open Hue Widget to pair your bridge.")
            }
            let rooms = try await Bridge(pairing).rooms()
            let count = context.family == .systemMedium ? 2 : 4
            let index = min(max(1, configuration.page), 1000) - 1
            let selected = Array(rooms.dropFirst(index * count).prefix(count))
            return Snapshot(date: .now, rooms: selected,
                            message: selected.isEmpty ? "No rooms on this page. Edit the widget." : nil)
        } catch {
            return Snapshot(date: .now, rooms: [], message: "Bridge unavailable. Check Wi-Fi or VPN, then open Hue Widget.")
        }
    }
}

struct WidgetCard: View {
    let room: Room

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Link(destination: URL(string: "huewidget://panel")!.appendingPathComponent(room.id)) {
                    RoomName(room: room)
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
            .invalidatableContent()
        }
        .padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 3)
        .background { RoomSurface(room: room) }
    }
}

struct WidgetContent: View {
    let entry: Snapshot
    @Environment(\.widgetFamily) var family

    var body: some View {
        GeometryReader { geo in
            let count = family == .systemMedium ? 2 : 4
            let height = (geo.size.height - 16 - CGFloat(count - 1) * 7) / CGFloat(count)
            VStack(spacing: 7) {
                if let message = entry.message {
                    Link(destination: URL(string: "huewidget://settings")!) {
                        Label(message, systemImage: "lightbulb").font(.headline)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ForEach(entry.rooms) { room in
                        WidgetCard(room: room).frame(height: height)
                    }
                }
            }.padding(8)
        }
        .environment(\.colorScheme, .dark)
        .containerBackground(for: .widget) { Color(white: 0.115) }
    }
}

@main
struct HueRoomsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "HueRooms", intent: RoomPage.self, provider: Provider()) {
            WidgetContent(entry: $0)
        }
        .configurationDisplayName("Hue Rooms")
        .description("Click a brightness level, toggle a room or open its smooth dimmer.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
