import XCTest
@testable import HueCore

final class RoomsTests: XCTestCase {
    let rooms = Data(#"""
    {"errors":[],"data":[
      {"id":"l","metadata":{"name":"Living room","archetype":"living_room"},
       "children":[{"rid":"a","rtype":"device"},{"rid":"b","rtype":"device"}],
       "services":[{"rid":"x","rtype":"something"},{"rid":"g","rtype":"grouped_light"}]},
      {"id":"e","metadata":{"name":"Empty"},"children":[],"services":[]}
    ]}
    """#.utf8)

    func testRoomIconDefaultsAndCatalog() {
        XCTAssertEqual(RoomIcon.catalog.count, 40)
        XCTAssertEqual(Set(RoomIcon.catalog.map(\.id)).count, RoomIcon.catalog.count)
        XCTAssertEqual(RoomIcon.automaticSymbol(for: "office"), "briefcase.fill")
        XCTAssertEqual(RoomIcon.automaticSymbol(for: "study"), "briefcase.fill")
        XCTAssertEqual(RoomIcon.automaticSymbol(for: "unknown"), "lightbulb.fill")
        XCTAssertTrue(RoomIcon.catalog.contains { $0.symbol == "person.crop.rectangle.fill" })
        XCTAssertTrue(RoomIcon.catalog.contains { $0.symbol == "laptopcomputer" })
    }

    func testRoomIconRoundTripRenameAndReset() throws {
        let office = Room(id: "office-id", name: "Office", archetype: "office",
                          group: "g", level: 40, palette: [.warm])
        let other = Room(id: "other-id", name: "Office", archetype: "office",
                          group: "g2", level: 40, palette: [.warm])
        let icon = try XCTUnwrap(RoomIcon.catalog.first { $0.symbol == "laptopcomputer" })
        var choices = RoomIconPreferences()
        XCTAssertEqual(choices.symbol(for: office), "briefcase.fill")
        choices.set(icon, for: office.id)
        XCTAssertEqual(choices.symbol(for: other), "briefcase.fill")
        let stored = try PropertyListEncoder().encode(choices)
        var restored = try PropertyListDecoder().decode(RoomIconPreferences.self, from: stored)
        let renamed = Room(id: office.id, name: "Studio", archetype: "other",
                           group: "g", level: 70, palette: [.warm])
        XCTAssertEqual(restored, choices)
        XCTAssertEqual(restored.symbol(for: renamed), "laptopcomputer")
        XCTAssertEqual(restored.choice(for: office.id), icon)
        restored.set(nil, for: office.id)
        XCTAssertNil(restored.choice(for: office.id))
        XCTAssertEqual(restored.symbol(for: renamed), "lightbulb.fill")
    }

    func testUnknownStoredIconFallsBackToAutomatic() throws {
        let room = Room(id: "r", name: "My room", archetype: "office",
                        group: nil, level: 0, palette: [])
        let data = Data(#"{"choices":{"r":"not.a.real.symbol"}}"#.utf8)
        let decoded = try JSONDecoder().decode(RoomIconPreferences.self, from: data)
        XCTAssertNil(decoded.choice(for: room.id))
        XCTAssertEqual(decoded.symbol(for: room), "briefcase.fill")
    }

    func testRoomIconsFollowBridgeIdentityNotAddressOrAPIKey() throws {
        let first = Pairing(host: "192.168.1.2", key: "old", fingerprint: Data([1, 2]))
        var choices = RoomIconPreferences()
        choices.set(RoomIcon.catalog.first, for: "r")
        let stored = SavedRoomIcons(choices, for: first)
        let roundTrip = try PropertyListDecoder().decode(SavedRoomIcons.self,
            from: PropertyListEncoder().encode(stored))
        XCTAssertEqual(roundTrip.preferences, choices)
        XCTAssertTrue(roundTrip.belongs(to: first))
        XCTAssertTrue(roundTrip.belongs(to: try first.moved(to: "192.168.1.3")))
        XCTAssertTrue(roundTrip.belongs(to: Pairing(host: first.host, key: "new", fingerprint: first.fingerprint)))
        XCTAssertFalse(roundTrip.belongs(to: Pairing(host: first.host, key: first.key, fingerprint: Data([3, 4]))))
    }

    func testRoomPaletteAndMembership() throws {
        let lights = Data(#"""
        {"errors":[],"data":[
          {"id":"1","owner":{"rid":"a","rtype":"device"},"on":{"on":true},
           "dimming":{"brightness":62.2},"gradient":{"points":[
            {"color":{"xy":{"x":0.68,"y":0.31}}},
            {"color":{"xy":{"x":0.16,"y":0.07}}}]}},
          {"id":"2","owner":{"rid":"b","rtype":"device"},"on":{"on":false},"dimming":{"brightness":10}},
          {"id":"3","owner":{"rid":"c","rtype":"device"},"on":{"on":true}}]}
        """#.utf8)
        let result = try Rooms.decode(rooms: rooms, lights: lights)
        XCTAssertEqual(result.map(\.name), ["Empty", "Living room"])
        XCTAssertNil(result[0].group)
        XCTAssertFalse(result[0].isOn)
        let living = result[1]
        XCTAssertEqual(living.group, "g")
        XCTAssertEqual(living.level, 62)
        XCTAssertEqual(living.palette.count, 2)
        XCTAssertGreaterThan(living.palette[0].red, living.palette[0].blue)
        XCTAssertGreaterThan(living.palette[1].blue, living.palette[1].red)
    }

    func testTemperatureAndMean() throws {
        let lights = Data(#"""
        {"errors":[],"data":[
          {"id":"1","owner":{"rid":"a","rtype":"device"},"on":{"on":true},
           "dimming":{"brightness":20},"color_temperature":{"mirek":450,"mirek_valid":true}},
          {"id":"2","owner":{"rid":"b","rtype":"device"},"on":{"on":true},
           "dimming":{"brightness":80},"color_temperature":{"mirek":155,"mirek_valid":true}}]}
        """#.utf8)
        let living = try Rooms.decode(rooms: rooms, lights: lights)[1]
        XCTAssertEqual(living.level, 50)
        XCTAssertLessThan(living.palette[0].blue, living.palette[1].blue)
        XCTAssertNil(RGB.chromaticity(x: 0.5, y: 0))
    }

    func testGroupReadbackAfterDimmerDeadline() throws {
        let lamps = Data(#"""
        {"errors":[],"data":[{"id":"1","owner":{"rid":"a","rtype":"device"},
         "on":{"on":true},"dimming":{"brightness":78},"color":{"xy":{"x":0.63,"y":0.30}}}]}
        """#.utf8)
        let groups = Data(#"""
        {"errors":[],"data":[{"id":"other","on":{"on":false}},
          {"id":"g","on":{"on":true},"dimming":{"brightness":29.9}}]}
        """#.utf8)
        let snapshot = try Rooms.decode(rooms: rooms, lights: lamps, groups: groups)
        let fallback = try Rooms.decode(rooms: rooms, lights: lamps)
        XCTAssertEqual(fallback[1].level, 78)
        XCTAssertEqual(snapshot[1].palette, fallback[1].palette)
        let now = ContinuousClock.now
        var feedback = DimmerFeedback()
        feedback.acknowledged(.brightness(30), group: "g", now: now)
        XCTAssertTrue(feedback.reconcile(fallback, now: now + .seconds(1)).retry)
        let stable = feedback.reconcile(snapshot, now: now + .seconds(3))
        XCTAssertEqual(stable.rooms[1].level, 30)
        XCTAssertFalse(stable.retry)
        let off = Data(#"{"errors":[],"data":[{"id":"g","on":{"on":false},"dimming":{"brightness":78}}]}"#.utf8)
        XCTAssertEqual(try Rooms.decode(rooms: rooms, lights: lamps, groups: off)[1].level, 0)
        for unsupported in ["{}", #"{"errors":[{"description":"unsupported"}],"data":[]}"#,
                            #"{"errors":[],"data":[{"id":"g","on":{"on":true}}]}"#] {
            XCTAssertEqual(try Rooms.decode(rooms: rooms, lights: lamps, groups: Data(unsupported.utf8)), fallback)
        }
    }

    func testSmallRoundingDoesNotBlockOtherRoomUpdates() {
        let room = Room(id: "r", name: "Room", archetype: "other", group: "g", level: 49, palette: [.warm])
        var feedback = DimmerFeedback()
        feedback.acknowledged(.brightness(50), group: "g")
        XCTAssertFalse(feedback.reconcile([room]).retry)
        var off = room
        off.level = 0
        feedback.acknowledged(.brightness(1), group: "g")
        XCTAssertTrue(feedback.reconcile([off]).retry)
    }

    func testTenBrightnessDashes() {
        for step in 0...10 {
            let level = step * 10
            XCTAssertEqual(BrightnessSteps.filled(level), step)
            XCTAssertEqual(BrightnessSteps.adjusted(level, increasing: true), min(100, level + 10))
            XCTAssertEqual(BrightnessSteps.adjusted(level, increasing: false), max(0, level - 10))
        }
        XCTAssertEqual(BrightnessSteps.filled(1), 1)
        XCTAssertEqual(BrightnessSteps.filled(62), 6)
        XCTAssertEqual(BrightnessSteps.filled(69), 7)
        XCTAssertEqual(BrightnessSteps.adjusted(62, increasing: true), 70)
        XCTAssertEqual(BrightnessSteps.adjusted(8, increasing: false), 0)
        XCTAssertEqual(BrightnessSteps.adjusted(95, increasing: true), 100)
    }

    func testEveryStartingLevelMovesExactlyOneVisibleDash() {
        for level in 0...100 {
            for up in [false, true] {
                let next = BrightnessSteps.adjusted(level, increasing: up)
                let expected = min(10, max(0, BrightnessSteps.filled(level) + (up ? 1 : -1)))
                XCTAssertEqual(next, expected * 10)
                XCTAssertEqual(BrightnessSteps.filled(next), expected)
            }
        }
        var value = 62
        for up in [false, false, false, true] {
            value = BrightnessSteps.adjusted(value, increasing: up)
        }
        XCTAssertEqual(value, 40)
    }

    func testRepeatedStepsUseAcknowledgedLevelUntilExpiry() {
        let now = ContinuousClock.now
        var feedback = DimmerFeedback()
        for level in [20, 30, 40] {
            feedback.acknowledged(.brightness(level), group: "a", now: now)
            let previous = feedback.recentLevel(for: "a", now: now + .milliseconds(250))
            XCTAssertEqual(previous.map { BrightnessSteps.adjusted($0, increasing: true) }, level + 10)
            XCTAssertNil(feedback.recentLevel(for: "b", now: now))
        }
        XCTAssertNil(feedback.recentLevel(for: "a", now: now + .seconds(2)))
        feedback.acknowledged(.power(true), group: "a", now: now)
        XCTAssertNil(feedback.recentLevel(for: "a", now: now))
    }

    func testPowerAndLevels() throws {
        func fields(_ command: RoomCommand) throws -> [String: [String: Any]] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: command.body) as? [String: [String: Any]])
        }
        for value in [-1, 0] {
            let off = try fields(.brightness(value))
            XCTAssertEqual(off["on"]?["on"] as? Bool, false)
            XCTAssertNil(off["dimming"])
        }
        for value in [1, 53, 100, 120] {
            let on = try fields(.brightness(value))
            XCTAssertEqual(on["on"]?["on"] as? Bool, true)
            XCTAssertEqual(on["dimming"]?["brightness"] as? Int, min(100, value))
            XCTAssertEqual(Set(on.keys), Set(["on", "dimming"]))
        }
        XCTAssertNil(try fields(.power(true))["dimming"])
    }

    func testSoftGradientForUniformPalette() {
        let color = RGB(0.9, 0.5, 0.2)
        XCTAssertEqual(RGB.softenedGradient([]), [.warm, .warm])
        XCTAssertEqual(RGB.softenedGradient([color]), [color, color])
        for sample in RGB.softenedGradient([color, color, color]) {
            XCTAssertEqual(sample.red, color.red, accuracy: 1e-9)
            XCTAssertEqual(sample.green, color.green, accuracy: 1e-9)
            XCTAssertEqual(sample.blue, color.blue, accuracy: 1e-9)
        }
    }

    func testSoftGradientPreservesBroadColorTransitions() {
        let warm = RGB(1, 0.3, 0.1)
        let cool = RGB(0.1, 0.3, 1)
        let stops = RGB.softenedGradient([warm, cool])
        XCTAssertEqual(stops.count, 33)
        XCTAssertGreaterThan(stops[0].red, stops[0].blue)
        XCTAssertGreaterThan(stops[32].blue, stops[32].red)
        XCTAssertEqual(stops[16].red, stops[16].blue, accuracy: 1e-9)
        for (left, right) in zip(stops, stops.dropFirst()) {
            XCTAssertGreaterThanOrEqual(left.red, right.red)
            XCTAssertLessThan(left.red - right.red, 0.04)
            XCTAssertLessThan(right.blue - left.blue, 0.04)
        }
    }

    func testSoftGradientDampensNarrowColorStripes() {
        let red = RGB(1, 0.2, 0.2), yellow = RGB(1, 0.9, 0.1)
        let striped = (0..<12).map { $0.isMultiple(of: 2) ? red : yellow }
        let stops = RGB.softenedGradient(striped)
        let center = stops[8...24].map(\.green)
        let range = (center.max() ?? 0) - (center.min() ?? 0)
        XCTAssertLessThan(range, 0.08)
        for stop in stops {
            XCTAssertEqual(stop.red, 1, accuracy: 1e-9)
            XCTAssertTrue((0.2...0.9).contains(stop.green))
            XCTAssertTrue((0.1...0.2).contains(stop.blue))
        }
    }

    func testLateReadCannotUndoLatestDimmerCommand() {
        let now = ContinuousClock.now
        var feedback = DimmerFeedback()
        let kitchen = Room(id: "k", name: "Kitchen", archetype: "kitchen", group: "g", level: 75, palette: [.warm])
        let hall = Room(id: "h", name: "Hall", archetype: "hall", group: "h", level: 33, palette: [.warm])
        feedback.acknowledged(.brightness(60), group: "g", now: now)
        feedback.acknowledged(.brightness(25), group: "g", now: now)
        let stale = feedback.reconcile([kitchen, hall], now: now + .milliseconds(600))
        XCTAssertEqual(stale.rooms.map(\.level), [25, 33])
        XCTAssertTrue(stale.retry)
        let confirmed = feedback.reconcile(stale.rooms, now: now + .seconds(1))
        XCTAssertFalse(confirmed.retry)
        XCTAssertEqual(feedback.reconcile([kitchen], now: now + .seconds(1)).rooms, [kitchen])
    }

    func testTimeoutAndFailedWritesReleaseDimmer() {
        let now = ContinuousClock.now
        let old = Room(id: "r", name: "Room", archetype: "other", group: "g", level: 70, palette: [.warm])
        var feedback = DimmerFeedback()
        feedback.acknowledged(.brightness(0), group: "g", now: now)
        XCTAssertEqual(feedback.reconcile([old], now: now).rooms.first?.level, 0)
        XCTAssertEqual(feedback.reconcile([old], now: now + .seconds(2)).rooms, [old])
        feedback.acknowledged(.brightness(100), group: "g", now: now)
        feedback.cancel("g")
        XCTAssertFalse(feedback.reconcile([old], now: now).retry)
    }

    func testBridgeErrors() {
        let error = Data(#"{"errors":[{"description":"not authorized"}],"data":[]}"#.utf8)
        XCTAssertThrowsError(try Rooms.decode(rooms: rooms, lights: error))
    }

    func testPrivateAddresses() {
        for host in ["10.0.1.2", "172.16.1.1", "172.31.1.1", "192.168.4.44"] {
            XCTAssertTrue(Pairing.validHost(host))
        }
        for host in ["", "8.8.8.8", "172.32.2.1", "10.1.2.3:80", "127.0.0.1", "10.0.0.2/path"] {
            XCTAssertFalse(Pairing.validHost(host))
        }
    }
}
