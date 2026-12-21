import Foundation

public struct RGB: Equatable, Sendable, Codable {
    public let red, green, blue: Double
    public init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let warm = RGB(1, 0.81, 0.55)

    /// Create a soft visual approximation of the reported palette without changing
    /// the underlying lamp state. Blur the interpolated colors over a fixed fraction
    /// of the card width so densely packed gradient points cannot make sharp stripes.
    public static func softenedGradient(_ palette: [RGB]) -> [RGB] {
        guard let first = palette.first else { return [.warm, .warm] }
        guard palette.count > 1 else { return [first, first] }

        func sample(at position: Double) -> RGB {
            let index = min(1, max(0, position)) * Double(palette.count - 1)
            let lower = Int(index)
            let upper = min(lower + 1, palette.count - 1)
            let fraction = index - Double(lower)
            let a = palette[lower], b = palette[upper]
            return RGB(a.red + (b.red - a.red) * fraction,
                       a.green + (b.green - a.green) * fraction,
                       a.blue + (b.blue - a.blue) * fraction)
        }

        let sigma = 0.18
        let taps = (-12...12).map { tap in
            let distance = Double(tap) / 4
            return (offset: distance * sigma, weight: exp(-0.5 * distance * distance))
        }
        let total = taps.reduce(0.0) { $0 + $1.weight }

        return (0...32).map { index in
            let position = Double(index) / 32
            var red = 0.0, green = 0.0, blue = 0.0
            for tap in taps {
                let color = sample(at: position + tap.offset)
                red += color.red * tap.weight
                green += color.green * tap.weight
                blue += color.blue * tap.weight
            }
            return RGB(red / total, green / total, blue / total)
        }
    }

    // CIE xyY to linear sRGB (D65). Keep hue when normalizing out-of-gamut values.
    static func chromaticity(x: Double, y: Double) -> RGB? {
        guard x >= 0, y > 0.00001, x + y <= 1.001 else { return nil }
        let X = x / y, Z = (1 - x - y) / y
        let r = 3.2406 * X - 1.5372 - 0.4986 * Z
        let g = -0.9689 * X + 1.8758 + 0.0415 * Z
        let b = 0.0557 * X - 0.2040 + 1.0570 * Z
        let peak = max(r, g, b, 0.00001)
        func encode(_ component: Double) -> Double {
            let c = max(0, component / peak)
            return min(1, c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055)
        }
        return RGB(encode(r), encode(g), encode(b))
    }

    // Approximate a white-only lamp with the chromaticity of a black body.
    static func white(mirek: Double) -> RGB {
        let t = min(25000.0, max(1667.0, 1_000_000 / max(1, mirek)))
        let u = 1000 / t
        let x = t <= 4000
            ? ((-0.2661239 * u - 0.2343580) * u + 0.8776956) * u + 0.179910
            : ((-3.0258469 * u + 2.1070379) * u + 0.2226347) * u + 0.240390
        let y: Double
        if t <= 2222 {
            y = ((-1.1063814 * x - 1.3481102) * x + 2.18555832) * x - 0.20219683
        } else if t <= 4000 {
            y = ((-0.9549476 * x - 1.37418593) * x + 2.09137015) * x - 0.16748867
        } else {
            y = ((3.0817580 * x - 5.8733867) * x + 3.75112997) * x - 0.37001483
        }
        return chromaticity(x: x, y: y) ?? .warm
    }
}

public struct Room: Identifiable, Equatable, Sendable, Codable {
    public let id: String
    public let name: String
    public let archetype: String
    public let group: String?
    public var level: Int
    public var palette: [RGB]
    public var isOn: Bool { level > 0 }

    public init(id: String, name: String, archetype: String, group: String?,
                level: Int, palette: [RGB]) {
        self.id = id
        self.name = name
        self.archetype = archetype
        self.group = group
        self.level = level
        self.palette = palette
    }
}

// Local icon choices are independent of Hue's room state and never sent to a bridge.
public struct RoomIcon: Hashable, Identifiable, Sendable {
    public let symbol: String
    public let title: String
    public var id: String { symbol }

    public static let catalog: [RoomIcon] = [
        .init(symbol: "bed.double.fill", title: "Bedroom"),
        .init(symbol: "sofa.fill", title: "Living Room"),
        .init(symbol: "teddybear.fill", title: "Kids Room"),
        .init(symbol: "briefcase.fill", title: "Office"),
        .init(symbol: "laptopcomputer", title: "Workspace"),
        .init(symbol: "person.crop.rectangle.fill", title: "Badge"),
        .init(symbol: "desktopcomputer", title: "Desk"),
        .init(symbol: "refrigerator.fill", title: "Kitchen"),
        .init(symbol: "cooktop.fill", title: "Cooking"),
        .init(symbol: "fork.knife", title: "Dining Room"),
        .init(symbol: "cup.and.saucer.fill", title: "Coffee"),
        .init(symbol: "shower.fill", title: "Bathroom"),
        .init(symbol: "bathtub.fill", title: "Bath"),
        .init(symbol: "washer.fill", title: "Laundry"),
        .init(symbol: "dryer.fill", title: "Utility Room"),
        .init(symbol: "house.fill", title: "Home"),
        .init(symbol: "door.left.hand.closed", title: "Entrance"),
        .init(symbol: "stairs", title: "Stairs"),
        .init(symbol: "car.fill", title: "Garage"),
        .init(symbol: "bicycle", title: "Bikes"),
        .init(symbol: "leaf.fill", title: "Garden"),
        .init(symbol: "tree.fill", title: "Yard"),
        .init(symbol: "sun.max.fill", title: "Patio"),
        .init(symbol: "moon.stars.fill", title: "Outside"),
        .init(symbol: "dumbbell.fill", title: "Gym"),
        .init(symbol: "gamecontroller.fill", title: "Gaming"),
        .init(symbol: "tv.fill", title: "Cinema"),
        .init(symbol: "book.fill", title: "Library"),
        .init(symbol: "music.note", title: "Music"),
        .init(symbol: "guitars.fill", title: "Studio"),
        .init(symbol: "paintpalette.fill", title: "Art Room"),
        .init(symbol: "camera.fill", title: "Photography"),
        .init(symbol: "pawprint.fill", title: "Pets"),
        .init(symbol: "chair.lounge.fill", title: "Lounge"),
        .init(symbol: "shippingbox.fill", title: "Storage"),
        .init(symbol: "wrench.and.screwdriver.fill", title: "Workshop"),
        .init(symbol: "lamp.desk.fill", title: "Desk Lamp"),
        .init(symbol: "lamp.floor.fill", title: "Floor Lamp"),
        .init(symbol: "lightbulb.fill", title: "General"),
        .init(symbol: "sparkles", title: "Other")
    ]

    public static func automaticSymbol(for archetype: String) -> String {
        switch archetype {
        case "bedroom", "guest_room": return "bed.double.fill"
        case "living_room", "lounge": return "sofa.fill"
        case "office", "study": return "briefcase.fill"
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

public struct RoomIconPreferences: Codable, Equatable, Sendable {
    private var choices: [String: String] = [:]

    public init() {}

    public func choice(for roomID: String) -> RoomIcon? {
        guard let symbol = choices[roomID] else { return nil }
        return RoomIcon.catalog.first { $0.symbol == symbol }
    }

    public func symbol(for room: Room) -> String {
        choice(for: room.id)?.symbol ?? RoomIcon.automaticSymbol(for: room.archetype)
    }

    public mutating func set(_ icon: RoomIcon?, for roomID: String) {
        choices[roomID] = icon.flatMap { RoomIcon.catalog.contains($0) ? $0.symbol : nil }
    }
}

public enum RoomCommand: Equatable, Sendable, Codable {
    case power(Bool)
    case brightness(Int)

    public var body: Data {
        // Never send a color command when changing brightness. Let Hue retain the scene.
        var fields: [String: Any] = [:]
        switch self {
        case .power(let on):
            fields["on"] = ["on": on]
        case .brightness(let raw):
            let value = min(100, max(0, raw))
            fields["on"] = ["on": value > 0]
            if value > 0 { fields["dimming"] = ["brightness": value] }
        }
        return try! JSONSerialization.data(withJSONObject: fields)
    }
}

public struct HueReply<Item: Decodable>: Decodable {
    struct Problem: Decodable { let description: String? }
    private let errors: [Problem]
    private let data: [Item]
    public func checked() throws -> [Item] {
        if let error = errors.first {
            throw BridgeFailure(message: error.description ?? "The bridge rejected this request.")
        }
        return data
    }
}

public struct BridgeFailure: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(message: String) { self.message = message }
}

public enum Rooms {
    private struct Ref: Decodable { let rid, rtype: String }
    private struct Metadata: Decodable { let name: String; let archetype: String? }
    private struct Area: Decodable {
        let id: String
        let metadata: Metadata
        let children, services: [Ref]
    }
    private struct Lamp: Decodable {
        struct Power: Decodable { let on: Bool }
        struct Dimming: Decodable { let brightness: Double? }
        struct Temperature: Decodable { let mirek: Double?; let mirek_valid: Bool? }
        struct Color: Decodable {
            struct XY: Decodable { let x, y: Double }
            let xy: XY?
            var rgb: RGB? { xy.flatMap { RGB.chromaticity(x: $0.x, y: $0.y) } }
        }
        struct Gradient: Decodable {
            struct Point: Decodable { let color: Color }
            let points: [Point]?
            let mode: String?
        }
        let id: String
        let owner: Ref
        let on: Power
        let dimming: Dimming?
        let color: Color?
        let color_temperature: Temperature?
        let gradient: Gradient?

        var colors: [RGB] {
            let stops = gradient?.points?.compactMap { $0.color.rgb } ?? []
            if !stops.isEmpty {
                if gradient?.mode == "interpolated_palette_mirrored" {
                    return stops + Array(stops.dropLast().reversed())
                }
                return stops
            }
            if let t = color_temperature, t.mirek_valid != false, let m = t.mirek, m > 0 {
                return [.white(mirek: m)]
            }
            return [color?.rgb ?? .warm]
        }
    }

    // Use the same grouped_light resource for readback and writes. Its
    // members can still report the pre-transition state after a grouped PUT.
    private struct Group: Decodable {
        let id: String
        let on: Lamp.Power?
        let dimming: Lamp.Dimming?

        func level(fallback: Int) -> Int {
            guard let on else { return fallback }
            guard on.on else { return 0 }
            guard let value = dimming?.brightness else { return fallback }
            return Int(min(100, max(1, value.rounded())))
        }
    }

    public static func decode(rooms: Data, lights: Data, groups: Data? = nil) throws -> [Room] {
        let decoder = JSONDecoder()
        let areas = try decoder.decode(HueReply<Area>.self, from: rooms).checked()
        let lamps = try decoder.decode(HueReply<Lamp>.self, from: lights).checked()
        let states = groups.flatMap { try? decoder.decode(HueReply<Group>.self, from: $0).checked() } ?? []
        return areas.map { area in
            let members = area.children.flatMap { child in
                lamps.filter { child.rtype == "light" ? $0.id == child.rid : $0.owner.rid == child.rid }
            }
            let active = members.filter { $0.on.on }
            let sum = active.reduce(0.0) { $0 + ($1.dimming?.brightness ?? 100) }
            let brightness = active.isEmpty ? 0 : min(100, max(1, Int(min(100, max(0, sum / Double(active.count))).rounded())))
            let palette = (active.isEmpty ? members : active).flatMap { $0.colors }
            let group = area.services.first { $0.rtype == "grouped_light" }?.rid
            let state = states.first { $0.id == group }
            let level = members.isEmpty ? 0 : (state?.level(fallback: brightness) ?? brightness)
            return Room(id: area.id, name: area.metadata.name,
                        archetype: area.metadata.archetype ?? "other",
                        group: members.isEmpty ? nil : group,
                        level: level, palette: palette.isEmpty ? [.warm] : palette)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

// Commands may be acknowledged before the per-lamp read API reflects the
// transition. Hold only the affected group, and only for a bounded interval.
public struct DimmerFeedback: Sendable {
    private struct Target: Sendable {
        let value: Int
        let deadline: ContinuousClock.Instant
    }
    private var targets: [String: Target] = [:]
    public init() {}

    public mutating func acknowledged(_ command: RoomCommand, group: String,
                                      now: ContinuousClock.Instant = .now) {
        switch command {
        case .brightness(let value):
            targets[group] = Target(value: min(100, max(0, value)), deadline: now + .seconds(2))
        case .power:
            targets[group] = nil
        }
    }

    public func recentLevel(for group: String, now: ContinuousClock.Instant = .now) -> Int? {
        guard let target = targets[group], now < target.deadline else { return nil }
        return target.value
    }

    public mutating func cancel(_ group: String) { targets[group] = nil }

    public mutating func reconcile(_ incoming: [Room], now: ContinuousClock.Instant = .now)
        -> (rooms: [Room], retry: Bool) {
        targets = targets.filter { $0.value.deadline > now }
        var result = incoming
        var retry = false
        for index in result.indices {
            guard let group = result[index].group, let target = targets[group] else { continue }
            let reported = result[index].level
            // Hue can round a value by one point. Never confuse off with 1%.
            let quantized = reported > 0 && target.value > 0 && abs(reported - target.value) == 1
            if reported == target.value || quantized {
                targets[group] = nil
            } else {
                result[index].level = target.value
                retry = true
            }
        }
        return (result, retry)
    }
}

// Use the same scale for drawing and stepping, including off and very dim lights.
public enum BrightnessSteps {
    public static func filled(_ level: Int) -> Int {
        guard level > 0 else { return 0 }
        return max(1, (min(100, level) + 5) / 10)
    }

    public static func adjusted(_ level: Int, increasing: Bool) -> Int {
        let next = filled(level) + (increasing ? 1 : -1)
        return max(0, min(10, next)) * 10
    }
}
