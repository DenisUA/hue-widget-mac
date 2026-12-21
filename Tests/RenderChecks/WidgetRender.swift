import AppKit
import SwiftUI

// Exercise the same SwiftUI content as the extension without requiring a
// signed WidgetKit installation, a real Keychain item or a Hue Bridge.
@main
struct WidgetRender {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        for count in [2, 4] {
            let size = CGSize(width: 344, height: count == 2 ? 160 : 344)
            let rooms = Array(PreviewRooms.all.prefix(count))
            @MainActor func render(_ values: [Room], message: String? = nil, saved: Bool = false) -> Data {
                let entry = Snapshot(date: .now, rooms: values, message: message,
                                     savedAt: saved ? Date(timeIntervalSinceNow: -3600) : nil)
                let content = RoomsLayout(entry: entry, count: count)
                    .frame(width: size.width, height: size.height)
                    .background(Color.black)
                let renderer = ImageRenderer(content: content)
                renderer.scale = 2
                guard let image = renderer.cgImage,
                      image.width == Int(size.width) * 2, image.height == Int(size.height) * 2,
                      let data = image.dataProvider?.data else { fatalError("Missing widget image") }
                return data as Data
            }
            let original = render(rooms)
            func verify(_ data: Data, _ feature: String, comparedTo base: Data) {
                precondition(data.count == base.count)
                let changed = zip(data, base).reduce(0) { $0 + (abs(Int($1.0) - Int($1.1)) > 20 ? 1 : 0) }
                print("Widget rows=\(count) \(feature): \(changed) changed channels")
                precondition(changed > 100, "Invisible widget content: " + feature)
            }
            for index in rooms.indices {
                var changed = rooms
                let room = rooms[index]
                changed[index] = Room(id: room.id, name: "XX", archetype: room.archetype,
                                      group: room.group, level: room.level, palette: room.palette)
                verify(render(changed), "name \(index)", comparedTo: original)
                changed[index] = Room(id: room.id, name: room.name, archetype: "garage",
                                      group: room.group, level: room.level, palette: room.palette)
                verify(render(changed), "symbol \(index)", comparedTo: original)
            }
            var dimmed = rooms
            dimmed[1].level = 12
            verify(render(dimmed), "dimmer", comparedTo: original)
            verify(render(rooms, saved: true), "saved indicator", comparedTo: original)
            verify(render([], message: "Bridge unavailable"), "empty state",
                   comparedTo: render([], message: "No rooms on this page"))
        }
    }
}
