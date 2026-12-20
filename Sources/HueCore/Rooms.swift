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

    /// Render the filtered palette into an opaque, smoothly shaded RGBA image.
    /// WidgetKit can archive a single image instead of a stack of gradient views.
    public static func widgetGradientRGBA(_ palette: [RGB], width: Int, height: Int) -> Data {
        guard width > 0, height > 0 else { return Data() }
        let stops = softenedGradient(palette)
        let columns = (0..<width).map { x -> RGB in
            let position = Double(x) / Double(max(1, width - 1)) * Double(stops.count - 1)
            let index = Int(position)
            let a = stops[index], b = stops[min(index + 1, stops.count - 1)]
            let t = position - Double(index)
            return RGB(a.red + (b.red - a.red) * t,
                       a.green + (b.green - a.green) * t,
                       a.blue + (b.blue - a.blue) * t)
        }
        var pixels = [UInt8]()
        pixels.reserveCapacity(width * height * 4)
        // Subtle ordered dithering avoids quantization bands in slow transitions.
        let dither = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
        for y in 0..<height {
            let t = Double(y) / Double(max(1, height - 1))
            let shade = 0.94 - 0.46 * t
            for (x, color) in columns.enumerated() {
                let noise = (Double(dither[(y % 4) * 4 + x % 4]) + 0.5) / 16 - 0.5
                for channel in [color.red, color.green, color.blue] {
                    let value = channel * shade * 255 + noise
                    pixels.append(UInt8(min(255, max(0, value.rounded()))))
                }
                pixels.append(255)
            }
        }
        return Data(pixels)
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

    public static func decode(rooms: Data, lights: Data) throws -> [Room] {
        let decoder = JSONDecoder()
        let areas = try decoder.decode(HueReply<Area>.self, from: rooms).checked()
        let lamps = try decoder.decode(HueReply<Lamp>.self, from: lights).checked()
        return areas.map { area in
            let members = area.children.flatMap { child in
                lamps.filter { child.rtype == "light" ? $0.id == child.rid : $0.owner.rid == child.rid }
            }
            let active = members.filter { $0.on.on }
            let sum = active.reduce(0.0) { $0 + ($1.dimming?.brightness ?? 100) }
            let brightness = active.isEmpty ? 0 : min(100, max(1, Int(min(100, max(0, sum / Double(active.count))).rounded())))
            let palette = (active.isEmpty ? members : active).flatMap { $0.colors }
            let group = area.services.first { $0.rtype == "grouped_light" }?.rid
            return Room(id: area.id, name: area.metadata.name,
                        archetype: area.metadata.archetype ?? "other",
                        group: members.isEmpty ? nil : group,
                        level: brightness, palette: palette.isEmpty ? [.warm] : palette)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
