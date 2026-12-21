import AppKit
import SwiftUI
import WidgetKit

// Exercise the same SwiftUI content as the extension without requiring a
// signed WidgetKit installation, a real Keychain item or a Hue Bridge.
@main
struct WidgetRender {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        // Evaluate the actual gallery configurations before rendering any cards.
        // Rendering RoomBoardView alone bypasses WidgetKit metadata validation.
        _ = HomeRooms().body
        _ = PagedRooms().body
        print("Home and Pages widget configurations constructed")
        let now = Date.now
        precondition(BoardRequest.isFresh(now, after: .distantPast, now: now))
        precondition(!BoardRequest.isFresh(now, after: now, now: now))
        precondition(!BoardRequest.isFresh(now.addingTimeInterval(-180), after: .distantPast, now: now))
        precondition((try? SetRoomLight.command(0)) == .brightness(0))
        precondition((try? SetRoomLight.command(100)) == .brightness(100))
        precondition((try? SetRoomLight.command(-1)) == .power(true))
        precondition((try? SetRoomLight.command(101)) == nil)
        let page = RoomBoard(PreviewRooms.all, size: .zero, capacity: 2, page: 2)
        precondition(page.rows == Array(PreviewRooms.all.suffix(2)))
        precondition(RoomBoard([], size: .zero, capacity: 4).notice != nil)
        precondition(RoomBoard(PreviewRooms.all, size: .zero, capacity: 4, page: 2).notice != nil)
        print("Board state, paging and command checks passed")
        for count in [2, 4] {
            let size = CGSize(width: 344, height: count == 2 ? 160 : 344)
            let rooms = Array(PreviewRooms.all.prefix(count))
            @MainActor func render(_ values: [Room], message: String? = nil, saved: Bool = false,
                                    export: Bool = false) -> Data {
                let entry = RoomBoard(values, size: size, capacity: count, notice: message, saved: saved)
                let content = RoomBoardView(board: entry)
                    .frame(width: size.width, height: size.height)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .environment(\.colorScheme, .dark)
                    .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                let renderer = ImageRenderer(content: content)
                renderer.scale = 2
                guard let image = renderer.cgImage,
                      image.width == Int(size.width) * 2, image.height == Int(size.height) * 2,
                      let data = image.dataProvider?.data else { fatalError("Missing widget image") }
                if export {
                    let destination = URL(fileURLWithPath: ".build/board-\(count).png")
                    let bitmap = NSBitmapImageRep(cgImage: image)
                    guard let png = bitmap.representation(using: .png, properties: [:]) else {
                        fatalError("Could not encode preview")
                    }
                    do { try png.write(to: destination) } catch { fatalError(error.localizedDescription) }
                }
                return data as Data
            }
            let original = render(rooms, export: true)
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
            var warm = rooms
            warm[1].palette = [RGB(1, 0.4, 0.27), RGB(1, 0.84, 0.36)]
            verify(render(warm), "palette", comparedTo: original)
            var off = rooms
            off[1].level = 0
            verify(render(off), "switch off", comparedTo: original)
            verify(render([], message: "Bridge unavailable"), "empty state",
                   comparedTo: render([], message: "No rooms on this page"))
        }
    }
}
