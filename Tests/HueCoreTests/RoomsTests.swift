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
