import AppIntents
import SwiftUI
import WidgetKit
#if SWIFT_PACKAGE
import HueCore
#endif

enum HueWidgetIdentity {
    // Preserve the existing configurable widget and its saved page numbers.
    static let kind = "HueRoomBoardPages"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    static func refreshBoards() {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}

// Both targets need the configuration types so the app can decode installed widgets.
struct ChooseRoomsPage: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Hue Rooms"
    @Parameter(title: "Page", default: 1) var number: Int
    @Parameter(title: "Rooms", description: "Leave empty to show the selected page.",
               size: [.systemMedium: .init(min: 0, max: 2), .systemLarge: .init(min: 0, max: 4)])
    var rooms: [WidgetRoom]?
}

struct WidgetRoom: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Room"
    static var defaultQuery = WidgetRoomQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct WidgetRoomQuery: EntityQuery {
    func suggestedEntities() async throws -> [WidgetRoom] {
        guard let pairing = try Vault.read(), let state = Vault.cachedRooms(for: pairing) else { return [] }
        return state.rooms.map { WidgetRoom(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [WidgetRoom] {
        let available = try await suggestedEntities()
        return identifiers.compactMap { id in available.first { $0.id == id } }
    }
}

extension Room {
    var ink: Color {
        guard isOn, !palette.isEmpty else { return .primary }
        let luma = palette.reduce(0.0) { $0 + 0.213 * $1.red + 0.715 * $1.green + 0.072 * $1.blue }
        return luma / Double(palette.count) > 0.59 ? .black.opacity(0.8) : .white
    }

    var symbol: String {
        switch archetype {
        case "bedroom", "guest_room": return "bed.double.fill"
        case "living_room", "lounge": return "sofa.fill"
        case "office", "study": return "chair.lounge.fill"
        case "kids_bedroom", "nursery": return "teddybear.fill"
        case "kitchen": return "refrigerator.fill"
        case "dining": return "fork.knife"
        case "bathroom", "toilet": return "shower.fill"
        case "garage", "carport": return "car.fill"
        case "garden", "front_yard", "backyard": return "leaf.fill"
        case "balcony", "terrace", "porch", "outdoor": return "sun.max.fill"
        case "hallway", "front_door", "home": return "house.fill"
        case "stairs", "upstairs", "downstairs": return "stairs"
        case "laundry_room": return "washer.fill"
        case "gym": return "dumbbell.fill"
        case "gaming_room": return "gamecontroller.fill"
        case "tv", "home_cinema": return "tv.fill"
        default: return "lightbulb.fill"
        }
    }
}

struct RoomSurface: View {
    let room: Room

    private var surface: some View {
        ZStack {
            if room.isOn {
                let colors = RGB.softenedGradient(room.palette).map {
                    Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue)
                }
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
                // Keep the soft color field visible, with gentle depth towards the dimmer.
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.08), location: 0),
                    .init(color: .black.opacity(0.23), location: 0.48),
                    .init(color: .black.opacity(0.45), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            } else {
                // A native translucent fill lets the system material underneath show through.
                Rectangle().fill(.fill.quaternary)
            }
        }
    }

    private var fallback: some View {
        surface.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            // Match the outside widget/panel corners, with a minimum radius for
            // the middle cards that have no nearby outer corner.
            surface.clipShape(ConcentricRectangle(
                uniformTopCorners: .concentric(minimum: .fixed(13)),
                uniformBottomCorners: .concentric(minimum: .fixed(13))
            ))
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }
}

struct RoomName: View {
    let room: Room
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: room.symbol)
                .font(.system(size: 21, weight: .semibold)).frame(width: 30)
            Text(room.name).font(.system(size: 17, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.72)
            Spacer(minLength: 0)
        }
        .foregroundStyle(room.ink)
        .contentShape(Rectangle())
    }
}

struct PowerSwitch: View {
    let on: Bool
    var body: some View {
        Capsule().fill(on ? Color.black.opacity(0.26) : Color.white.opacity(0.17))
            .frame(width: 48, height: 29)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.45), radius: 3, y: 2).padding(3.5)
            }
    }
}

struct Track: View {
    let level: Int
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let x = min(w, max(0, CGFloat(level) / 100 * w))
            ZStack(alignment: .leading) {
                Capsule().fill(level == 0 ? Color.white.opacity(0.085) : Color.black.opacity(0.19))
                    .frame(height: 7)
                if level > 0 {
                    Capsule().fill(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.64)],
                                                 startPoint: .leading, endPoint: .trailing))
                        .frame(width: x, height: 7)
                    Circle().fill(.white).frame(width: 15, height: 15)
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                        .offset(x: max(0, min(w - 15, x - 7.5)))
                }
            }.frame(width: w, height: proxy.size.height, alignment: .leading)
        }
    }
}

enum PreviewRooms {
    static let all: [Room] = [
        Room(id: "a", name: "Bedroom", archetype: "bedroom", group: "a", level: 0, palette: [.warm]),
        Room(id: "b", name: "Living room", archetype: "living_room", group: "b", level: 62,
             palette: [RGB(1, 0.61, 0.26), RGB(1, 0.85, 0.54), RGB(1, 0.96, 0.54)]),
        Room(id: "c", name: "Kids room", archetype: "kids_bedroom", group: "c", level: 0, palette: [.warm]),
        Room(id: "d", name: "Office", archetype: "office", group: "d", level: 0,
             palette: [RGB(0.48, 0.6, 1), RGB(0.85, 0.52, 1)])
    ]
}
