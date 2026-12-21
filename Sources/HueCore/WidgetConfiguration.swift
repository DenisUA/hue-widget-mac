import AppIntents
import WidgetKit

// Build these once in HueRooms.framework. WidgetKit archives qualified Swift
// type names, including the module name, when it saves a configuration.
public struct HueRoomIntents: AppIntentsPackage {}

public struct ChooseRoomsPage: WidgetConfigurationIntent {
    public init() {}
    public static var title: LocalizedStringResource = "Hue Rooms"
    @Parameter(title: "Page", default: 1) public var number: Int
    @Parameter(title: "Rooms", description: "Choose rooms for this widget only. Leave empty to show the selected page.",
               size: [.systemMedium: .init(min: 0, max: 2), .systemLarge: .init(min: 0, max: 4)])
    public var rooms: [WidgetRoom]?
}

public struct WidgetRoom: AppEntity {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Room"
    public static var defaultQuery = WidgetRoomQuery()
    public let id: String
    public let name: String
    public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

public struct WidgetRoomQuery: EntityQuery {
    public init() {}

    public func suggestedEntities() async throws -> [WidgetRoom] {
        guard let pairing = try Vault.read(), let state = Vault.cachedRooms(for: pairing) else { return [] }
        return state.rooms.map { WidgetRoom(id: $0.id, name: $0.name) }
    }

    public func entities(for identifiers: [String]) async throws -> [WidgetRoom] {
        let available = try await suggestedEntities()
        return identifiers.compactMap { id in available.first { $0.id == id } }
    }
}
