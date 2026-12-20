import SwiftUI
#if SWIFT_PACKAGE
import HueCore
#endif

extension Room {
    var ink: Color {
        guard isOn, !palette.isEmpty else { return .white }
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
    var body: some View {
        let stops = room.palette.map { Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue) }
        ZStack {
            if room.isOn {
                LinearGradient(colors: stops.count > 1 ? stops : stops + stops,
                               startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, .black.opacity(0.48)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Color(nsColor: .controlBackgroundColor)
                Color.white.opacity(0.065)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .shadow(color: .black.opacity(0.19), radius: 3, y: 2)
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
