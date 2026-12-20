import AppIntents
import CoreGraphics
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
        try? await Task.sleep(for: .milliseconds(450))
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

// WidgetKit archives view content outside the companion app's process. Give
// the system widget a self-contained, precomposed color field and its own
// corner geometry instead of relying on the panel's material/gradient stack.
struct WidgetCardSurface: View {
    let room: Room
    let topEdge: Bool
    let bottomEdge: Bool

    private var gradientImage: CGImage? {
        let width = 512, height = 128
        let pixels = RGB.widgetGradientRGBA(room.palette, width: width, height: height)
        guard let provider = CGDataProvider(data: pixels as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
                           .union(.byteOrder32Big),
                       provider: provider, decode: nil, shouldInterpolate: true,
                       intent: .defaultIntent)
    }

    @ViewBuilder
    private var surface: some View {
        if room.isOn, let image = gradientImage {
            Image(decorative: image, scale: 1)
                .resizable().interpolation(.high)
                .accessibilityHidden(true)
        } else {
            // An inactive card is a small tint of the enclosing system material.
            Rectangle().fill(Color.primary.opacity(0.055))
        }
    }

    private var fallback: some View {
        surface.clipShape(UnevenRoundedRectangle(
            topLeadingRadius: topEdge ? 19 : 13,
            bottomLeadingRadius: bottomEdge ? 19 : 13,
            bottomTrailingRadius: bottomEdge ? 19 : 13,
            topTrailingRadius: topEdge ? 19 : 13,
            style: .continuous))
    }

    @ViewBuilder
    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            surface.clipShape(ConcentricRectangle(
                uniformTopCorners: topEdge ? .concentric(minimum: .fixed(19)) : .fixed(13),
                uniformBottomCorners: bottomEdge ? .concentric(minimum: .fixed(19)) : .fixed(13)))
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }
}

struct WidgetCard: View {
    let room: Room
    let topEdge: Bool
    let bottomEdge: Bool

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
        .background { WidgetCardSurface(room: room, topEdge: topEdge, bottomEdge: bottomEdge) }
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
                        WidgetCard(room: room,
                                   topEdge: room.id == entry.rooms.first?.id,
                                   bottomEdge: entry.rooms.count == count && room.id == entry.rooms.last?.id)
                            .frame(height: height)
                    }
                }
            }.padding(8)
        }
        .containerBackground(.ultraThinMaterial, for: .widget)
        .environment(\.colorScheme, .dark)
    }
}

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
