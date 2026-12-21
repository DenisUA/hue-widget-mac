import SwiftUI
import AppKit

final class DimmerPanel: NSPanel {
    var isPresented: Bool {
        isVisible && isKeyWindow && isOnActiveSpace && occlusionState.contains(.visible)
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Model()
    private var item: NSStatusItem?
    private var panel: DimmerPanel?
    private var settingsWindow: NSWindow?
    private var launchURL: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep(_:)),
                           name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake(_:)),
                           name: NSWorkspace.didWakeNotification, object: nil)
        model.restore()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "lightbulb", accessibilityDescription: "Hue Light Widget")
            button.toolTip = "Hue Light Widget \(HueWidgetIdentity.version) · Right-click for Settings"
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        if let url = launchURL { open(url) }
        else if !model.paired { settings() }
    }

    @objc private func willSleep(_ notification: Notification) { model.willSleep() }
    @objc private func didWake(_ notification: Notification) { model.didWake() }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        model.stopEvents()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, url.scheme == "huewidget" else { return }
        if item == nil { launchURL = url } else { open(url) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { settings() }
        return true
    }

    private func open(_ url: URL) {
        if url.host == "panel", model.paired { showPanel(room: url.lastPathComponent) }
        else { settings() }
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true || !model.paired {
            settings()
        } else if panel?.isPresented == true {
            panel?.orderOut(nil)
        } else {
            // Allow the menu bar to finish processing the press before taking focus.
            DispatchQueue.main.async { [weak self] in self?.showPanel() }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === panel else { return }
        DispatchQueue.main.async { [weak window] in
            guard let window, !window.isKeyWindow else { return }
            window.orderOut(nil)
        }
    }

    private func settings() {
        panel?.orderOut(nil)
        if settingsWindow == nil {
            let view = SettingsView(model: model) { [weak self] in
                self?.settingsWindow?.close()
                self?.showPanel()
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable]
            window.title = "Hue Light Widget Settings"
            window.appearance = NSAppearance(named: .darkAqua)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showPanel(room: String? = nil) {
        guard let screen = item?.button?.window?.screen ?? NSScreen.main else { return }
        model.focus = room
        model.refresh()
        let bounds = screen.visibleFrame
        let width: CGFloat = 378
        let count = model.rooms.isEmpty ? 4 : model.rooms.count
        let height = min(bounds.height - 24, CGFloat(count) * 102 + 76)
        let anchor = (item?.button).flatMap { button -> NSRect? in
            guard let window = button.window else { return nil }
            return window.convertToScreen(button.convert(button.bounds, to: nil))
        }
        let preferredX = (anchor?.midX ?? bounds.maxX) - width / 2
        let x = min(max(bounds.minX + 8, preferredX), max(bounds.minX + 8, bounds.maxX - width - 8))
        let top = min(bounds.maxY - 4, (anchor?.minY ?? bounds.maxY) - 4)
        let frame = NSRect(x: x, y: max(bounds.minY, top - height),
                           width: width, height: height)
        let win = panel ?? DimmerPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        // One dismissal path. Automatic application deactivation used to
        // hide the panel while the status button still treated it as open.
        win.hidesOnDeactivate = false
        win.delegate = self
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.appearance = NSAppearance(named: .darkAqua)
        win.level = .floating
        win.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        if panel == nil {
            win.contentView = NSHostingView(rootView: PanelView(model: model) { [weak self] in self?.settings() })
            panel = win
        }
        win.setFrame(frame, display: true)
        win.makeKeyAndOrderFront(nil)
    }
}

@main
struct HueWidgetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene { Settings { EmptyView() } }
}
