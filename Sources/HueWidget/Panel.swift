import SwiftUI
import ServiceManagement
#if SWIFT_PACKAGE
import HueCore
#else
import HueRooms
#endif

struct PanelView: View {
    @ObservedObject var model: Model
    let settings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ROOMS").font(.system(size: 11, weight: .semibold)).tracking(1.8)
                .foregroundStyle(.secondary).padding(.leading, 5)
            if let message = model.error {
                Button { model.refresh() } label: {
                    Label(message + " Retry", systemImage: "arrow.clockwise")
                        .font(.caption).lineLimit(3)
                }.buttonStyle(.plain)
            }
            if model.rooms.isEmpty {
                Spacer()
                Button("Open Settings", action: settings).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 11) {
                            ForEach(model.rooms) { room in
                                RoomCard(room: room, icon: model.roomIcons.symbol(for: room)) { model.change(room, to: $0) }
                                    .id(room.id)
                            }
                        }.padding(.bottom, 6)
                    }.scrollIndicators(.hidden)
                    .onAppear { if let id = model.focus { reader.scrollTo(id, anchor: .top) } }
                    .onChange(of: model.focus) { _, id in
                        if let id { reader.scrollTo(id, anchor: .top) }
                    }
                    .onChange(of: model.rooms.map(\.id)) { _, _ in
                        if let id = model.focus { reader.scrollTo(id, anchor: .top) }
                    }
                }
            }
        }
        .padding(12).padding(.top, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contextMenu {
            Button("Settings…", action: settings)
            Button("Refresh") { model.refresh() }
            Divider()
            Button("Quit Hue Light Widget") { NSApp.terminate(nil) }
        }
        .preferredColorScheme(.dark)
    }
}

struct RoomCard: View {
    let room: Room
    var icon: String? = nil
    let change: (RoomCommand) -> Void
    @GestureState private var dragging: Int?

    private func level(at x: CGFloat, width: CGFloat) -> Int {
        Int((100 * min(1, max(0, x / max(1, width)))).rounded())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RoomName(room: room, icon: icon)
                Button { change(.power(!room.isOn)) } label: { PowerSwitch(on: room.isOn) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Turn \(room.name) \(room.isOn ? "off" : "on")")
            }.padding(.horizontal, 4)
            Spacer(minLength: 0)
            GeometryReader { geo in
                Track(level: dragging ?? room.level)
                    .contentShape(Rectangle())
                    .highPriorityGesture(DragGesture(minimumDistance: 0)
                        .updating($dragging) { drag, value, transaction in
                            transaction.disablesAnimations = true
                            value = level(at: drag.location.x, width: geo.size.width)
                        }
                        .onChanged { drag in
                            change(.brightness(level(at: drag.location.x, width: geo.size.width)))
                        }
                        .onEnded { drag in
                            change(.brightness(level(at: drag.location.x, width: geo.size.width)))
                        })
                    .accessibilityElement()
                    .accessibilityLabel("\(room.name) brightness")
                    .accessibilityValue("\(room.level) percent")
                    .accessibilityAdjustableAction { direction in
                        change(.brightness(room.level + (direction == .increment ? 5 : -5)))
                    }
                    .help("\(room.level)%")
            }.frame(height: 27)
        }
        .disabled(room.group == nil)
        .padding(.horizontal, 12).padding(.top, 17).padding(.bottom, 3)
        .frame(height: 91)
        .background { RoomSurface(room: room) }
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model
    @StateObject private var discovery = Discovery()
    @State private var ip = ""
    @State private var launch = SMAppService.mainApp.status == .enabled
    @State private var confirm = false
    @State private var showReport = false
    @State private var report = ""
    let openPanel: () -> Void

    var body: some View {
        TabView {
            bridgeSettings
                .tabItem { Label("Hue Bridge", systemImage: "network") }
            RoomIconSettingsView(model: model)
                .tabItem { Label("Rooms", systemImage: "square.grid.2x2") }
            generalSettings
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .frame(width: 455, height: 470)
        .onAppear { ip = model.host; discovery.start() }
        .onDisappear { discovery.stop() }
        .onChange(of: discovery.hosts) { _, hosts in
            if ip.isEmpty, hosts.count == 1 { ip = hosts[0] }
        }
        .alert("Forget this bridge?", isPresented: $confirm) {
            Button("Forget", role: .destructive) { model.forget() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This removes the local key and room icon choices. Pair again to reconnect.") }
        .preferredColorScheme(.dark)
    }

    private var bridgeSettings: some View {
        Form {
            Section("Hue Bridge") {
                if model.paired {
                    Label("Paired with \(model.host)", systemImage: "checkmark.circle.fill")
                }
                TextField("Bridge IPv4", text: $ip, prompt: Text("192.168.1.20"))
                ForEach(discovery.hosts, id: \.self) { host in
                    Button("Use discovered bridge at \(host)") { ip = host }
                }
                Text("Pair on a trusted home network. Check the address in Hue, press the round bridge button, then click Pair.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button(model.paired ? "Pair Again" : "Pair") {
                        Task { await model.configure(ip, moving: false) }
                    }.disabled(!Pairing.validHost(ip))
                    if model.paired {
                        Button("Update IP") { Task { await model.configure(ip, moving: true) } }
                            .disabled(!Pairing.validHost(ip) || ip == model.host)
                        Button("Forget…") { confirm = true }
                    }
                    if model.busy { ProgressView().controlSize(.small) }
                }.disabled(model.busy)
                if let error = model.error { Text(error).font(.callout).foregroundStyle(.orange) }
                if model.paired {
                    Button("Show Rooms", action: openPanel)
                }
            }
        }.formStyle(.grouped)
    }

    private var generalSettings: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { launch }, set: { enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        launch = SMAppService.mainApp.status == .enabled
                        if enabled && !launch { SMAppService.openSystemSettingsLoginItems() }
                    } catch { model.error = error.localizedDescription }
                }))
                Text("Away from home, connect your Mac to the home VPN. The saved bridge address works over a routed VPN.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Link("Privacy Policy", destination: URL(string: "https://github.com/DenisUA/hue-widget-mac/blob/main/PRIVACY.md")!)
                    Spacer()
                    Link("Support", destination: URL(string: "https://github.com/DenisUA/hue-widget-mac/blob/main/SUPPORT.md")!)
                }
                .font(.callout)
                HStack {
                    Button("Quit") { NSApp.terminate(nil) }
                    Button("Widget Status") {
                        Task {
                            report = await model.widgetReport()
                            showReport = true
                        }
                    }
                    .alert("Notification Center", isPresented: $showReport) {
                        Button("Refresh Widget") { model.refreshWidget() }
                        Button("Close", role: .cancel) {}
                    } message: { Text(verbatim: report) }
                    Spacer()
                    Button("Show Rooms", action: openPanel).disabled(!model.paired)
                }
            }
        }.formStyle(.grouped)
    }
}

struct RoomIconSettingsView: View {
    @ObservedObject var model: Model
    @State private var selectedID: String?
    @State private var search = ""

    private var rooms: [Room] { model.roomsForIconSettings }
    private var selected: Room? { rooms.first { $0.id == selectedID } ?? rooms.first }
    private var filtered: [RoomIcon] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? RoomIcon.catalog : RoomIcon.catalog.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.symbol.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if rooms.isEmpty {
                Spacer()
                Text(model.paired ? "No rooms available." : "Pair your Hue Bridge first.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                if model.paired {
                    Button("Refresh Rooms") { model.refresh() }.frame(maxWidth: .infinity)
                }
                Spacer()
            } else {
                HStack {
                    Text("Rooms").font(.headline)
                    Spacer()
                    Button { model.refresh() } label: {
                        Image(systemName: "arrow.clockwise")
                    }.buttonStyle(.plain).help("Refresh Rooms").accessibilityLabel("Refresh Rooms")
                }
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(rooms) { room in
                            Button {
                                selectedID = room.id
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: model.roomIcons.symbol(for: room))
                                        .font(.system(size: 18, weight: .medium))
                                        .frame(width: 26)
                                    Text(verbatim: room.name).lineLimit(1)
                                    Spacer()
                                    if model.roomIcons.choice(for: room.id) == nil {
                                        Text("Automatic").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity)
                                .background(selected?.id == room.id ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.04),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            .accessibilityAddTraits(selected?.id == room.id ? .isSelected : [])
                        }
                    }
                }.frame(maxHeight: 145)
                if let room = selected {
                    Divider()
                    HStack {
                        Text(verbatim: "Choose icon for " + room.name).font(.headline).lineLimit(1)
                        Spacer()
                        Button("Automatic") { model.setRoomIcon(nil, roomID: room.id) }
                            .disabled(model.roomIcons.choice(for: room.id) == nil)
                    }
                    TextField("Search icons", text: $search)
                        .textFieldStyle(.roundedBorder)
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                            ForEach(filtered) { icon in
                                let chosen = model.roomIcons.symbol(for: room) == icon.symbol
                                Button {
                                    model.setRoomIcon(icon, roomID: room.id)
                                } label: {
                                    Image(systemName: icon.symbol)
                                        .font(.system(size: 23, weight: .medium))
                                        .frame(maxWidth: .infinity, minHeight: 45)
                                        .background(chosen ? Color.accentColor.opacity(0.38) : Color.primary.opacity(0.07),
                                                    in: RoundedRectangle(cornerRadius: 8))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(icon.title)
                                .accessibilityLabel(icon.title)
                                .accessibilityAddTraits(chosen ? .isSelected : [])
                            }
                        }
                        if filtered.isEmpty {
                            Text("No matching icons.").foregroundStyle(.secondary).padding()
                        }
                    }
                }
                if let error = model.roomIconError {
                    Text(verbatim: error).font(.caption).foregroundStyle(.orange)
                }
                Text("Icon choices apply to every Hue Rooms widget and the menu bar panel.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
