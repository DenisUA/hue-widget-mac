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
                                RoomCard(room: room) { model.change(room, to: $0) }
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
            Button("Quit Hue Widget") { NSApp.terminate(nil) }
        }
        .preferredColorScheme(.dark)
    }
}

struct RoomCard: View {
    let room: Room
    let change: (RoomCommand) -> Void
    @GestureState private var dragging: Int?

    private func level(at x: CGFloat, width: CGFloat) -> Int {
        Int((100 * min(1, max(0, x / max(1, width)))).rounded())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RoomName(room: room)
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
            }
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
        .frame(width: 455, height: 470)
        .onAppear { ip = model.host; discovery.start() }
        .onDisappear { discovery.stop() }
        .onChange(of: discovery.hosts) { _, hosts in
            if ip.isEmpty, hosts.count == 1 { ip = hosts[0] }
        }
        .alert("Forget this bridge?", isPresented: $confirm) {
            Button("Forget", role: .destructive) { model.forget() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This removes the local key. Pair again to reconnect.") }
        .preferredColorScheme(.dark)
    }
}
