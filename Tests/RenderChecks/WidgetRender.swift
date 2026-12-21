import AppKit
import HueRooms
import SwiftUI
import WidgetKit

// Exercise the same SwiftUI content as the extension without requiring a
// signed WidgetKit installation, a real Keychain item or a Hue Bridge.
@main
struct WidgetRender {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        // Rendering RoomBoardView alone bypasses WidgetKit metadata validation.
        // A saved configuration from 0.3.0 must resolve in the app as well as the extension.
        let archived = "8HueRooms06ChooseB4PageV"
        precondition(_typeByName(archived) == ChooseRoomsPage.self)
        print("Resolved archived HueRooms.ChooseRoomsPage from the embedded framework")
        _ = HueRoomsWidget().body
        precondition(HueWidgetIdentity.kind == "HueRoomBoardPages")
        print("Hue Rooms widget configuration constructed")
        let now = Date.now
        precondition(BoardRequest.isFresh(now, after: .distantPast, now: now))
        precondition(!BoardRequest.isFresh(now, after: now, now: now))
        precondition(!BoardRequest.isFresh(now.addingTimeInterval(-180), after: .distantPast, now: now))
        precondition((try? SetRoomLight.command(0)) == .brightness(0))
        precondition((try? SetRoomLight.command(100)) == .brightness(100))
        precondition((try? SetRoomLight.command(-1)) == .power(true))
        precondition((try? SetRoomLight.command(101)) == nil)
        // Exercise the actual command builders used by the widget's buttons.
        for startingLevel in 0...100 {
            for increasing in [true, false] {
                let next = BrightnessSteps.adjusted(startingLevel, increasing: increasing)
                let expected: RoomCommand? = next == startingLevel ? nil : .brightness(next)
                precondition(StepRoomLight.command(level: startingLevel, increasing: increasing) == expected)
            }
        }
        var level = 60
        for increasing in [false, false, false, true, true] {
            guard case .brightness(let next)? = StepRoomLight.command(level: level, increasing: increasing) else {
                fatalError("A step was lost")
            }
            level = next
        }
        precondition(level == 50)
        precondition(StepRoomLight.command(level: 10, increasing: false) == .brightness(0))
        precondition(StepRoomLight.command(level: 0, increasing: true) == .brightness(10))
        precondition((try? SetRoomLight.command(SetRoomLight.toggleValue(isOn: true))) == .brightness(0))
        precondition((try? SetRoomLight.command(SetRoomLight.toggleValue(isOn: false))) == .power(true))
        for value in stride(from: 10, through: 100, by: 10) {
            precondition((try? SetRoomLight.command(value)) == .brightness(value))
        }
        let page = RoomBoard(PreviewRooms.all, capacity: 2, page: 2)
        precondition(page.rows == Array(PreviewRooms.all.suffix(2)))
        precondition(RoomBoard([], capacity: 4).notice != nil)
        precondition(RoomBoard(PreviewRooms.all, capacity: 4, page: 2).notice != nil)
        let all = PreviewRooms.all
        let first = RoomBoard(all, capacity: 2)
        precondition(first.rows == Array(all.prefix(2)))
        let picks = ["d", "missing", "d", "a", "c", "b"]
        let chosen = RoomBoard(all, capacity: 2, page: 2, selectedIDs: picks)
        precondition(chosen.rows == [all[3], all[0]])
        let large = RoomBoard(all, capacity: 4, selectedIDs: picks)
        precondition(large.rows == [all[3], all[0], all[2], all[1]])
        let deleted = RoomBoard(all, capacity: 2, selectedIDs: ["missing"])
        precondition(deleted.rows.isEmpty && deleted.notice?.contains("Edit Widget") == true)
        let setup = RoomBoard([], capacity: 2, selectedIDs: picks, notice: "Pair")
        precondition(setup.notice == "Pair")
        // Six arbitrary rooms, split between independent widget configurations.
        let six = all + [
            Room(id: "e", name: "Kitchen", archetype: "kitchen", group: "e", level: 80, palette: [.warm]),
            Room(id: "f", name: "Workshop", archetype: "other", group: "f", level: 0, palette: [.warm])
        ]
        let top = RoomBoard(six, capacity: 4, selectedIDs: ["d", "b", "a", "f"])
        let bottom = RoomBoard(six, capacity: 2, selectedIDs: ["e", "c"])
        precondition(top.rows.map(\.id) == ["d", "b", "a", "f"])
        precondition(bottom.rows.map(\.id) == ["e", "c"])
        precondition(Set(top.rows.map(\.id)).isDisjoint(with: bottom.rows.map(\.id)))
        precondition(RoomBoard(six, capacity: 4, page: 2).rows.map(\.id) == ["e", "f"])
        precondition(RoomBoard(six, capacity: 2, page: 3).rows.map(\.id) == ["e", "f"])
        precondition(RoomBoard(six, capacity: 2, selectedIDs: ["missing", "f"]).rows.map(\.id) == ["f"])
        for icon in RoomIcon.catalog {
            precondition(NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil) != nil,
                         "Missing system symbol: " + icon.symbol)
        }
        print("Independent widget selections and all \(RoomIcon.catalog.count) system symbols checked")
        print("Board state, room selection, paging and command checks passed")
        for count in [2, 4] {
            let size = CGSize(width: 344, height: count == 2 ? 160 : 344)
            let rooms = Array(PreviewRooms.all.prefix(count))
            @MainActor func render(_ values: [Room], message: String? = nil, saved: Bool = false,
                                    export: Bool = false, preview: Bool = false,
                                    icons: RoomIconPreferences = RoomIconPreferences()) -> Data {
                var entry = preview ? BoardRequest.galleryBoard(capacity: count)
                    : RoomBoard(values, capacity: count, notice: message, saved: saved)
                if !preview { entry.icons = icons }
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
            let gallery = BoardRequest.galleryBoard(capacity: count)
            precondition(gallery.isPreview && gallery.rows == rooms)
            let preview = render(rooms, preview: true)
            // A black gallery image cannot have this range of visible color.
            precondition(preview.count == original.count)
            precondition(preview.contains { $0 > 220 })
            precondition(Set(preview).count > 80)
            print("Gallery preview rows=\(count) rendered with sample labels and controls")
            func verify(_ data: Data, _ feature: String, comparedTo base: Data) {
                precondition(data.count == base.count)
                let changed = zip(data, base).reduce(0) { $0 + (abs(Int($1.0) - Int($1.1)) > 20 ? 1 : 0) }
                print("Widget rows=\(count) \(feature): \(changed) changed channels")
                precondition(changed > 100, "Invisible widget content: " + feature)
            }
            var icons = RoomIconPreferences()
            icons.set(RoomIcon.catalog.first { $0.symbol == "briefcase.fill" }, for: rooms[0].id)
            verify(render(rooms, icons: icons), "custom room icon", comparedTo: original)
            icons.set(nil, for: rooms[0].id)
            precondition(render(rooms, icons: icons) == original, "Automatic icon must restore the original view")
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
            // Every individual dash must be visible, even at the smaller size.
            var ticks = rooms
            ticks[1].level = 10
            var previous = render(ticks)
            for step in 2...10 {
                ticks[1].level = step * 10
                let next = render(ticks)
                verify(next, "dash \(step)", comparedTo: previous)
                previous = next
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
