# Hue Light Widget for Mac

Control the rooms on a square Philips Hue Bridge from macOS Notification Center. The companion menu bar app adds continuous dimming. This independent project uses SwiftUI, WidgetKit, App Intents, AppKit and the local Hue API v2.

**Development build.** Signed installation, macOS 27.2 behavior and physical bridge control still need hardware testing. [Install locally](INSTALL.md) · [Roadmap](TODO.md) · [Changes](CHANGELOG.md) · [MIT](LICENSE)

## How to use it

| Action | Result |
| --- | --- |
| Open Notification Center | See two rooms in a medium widget or four in a large one. |
| Click a dash | Set the room to 10% through 100%. Each white dash represents a ten-point step. |
| Click − or + | Move one visible dash to the adjacent 10% mark. Reaching zero turns the room off. |
| Click the switch | Toggle the entire room. Power on leaves brightness selection to Hue. |
| Click the name or icon | Open a floating panel below the menu bar status item with the selected room in view. Drag continuously to set any whole percentage. |
| Right-click **Hue Rooms** → **Edit Widget** | Pick individual rooms or leave **Rooms** empty to use **Page** (default 1). |
| Right-click the menu bar bulb | Open settings for bridge pairing, room icons and launch at login. |

The widget rounds the indicator to the nearest step and shows at least one white dash while a room is on. The step buttons use the underlying brightness. [WidgetKit interaction](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities) does not provide the continuous drag gesture a normal app receives. macOS controls widget refresh times, appearance overrides and the widget context menu.

## Personalize your widgets

Add multiple copies of Hue Rooms. Right-click each one and use **Edit Widget → Rooms** to select up to two rooms in Medium or four in Large. Each copy has its own selection. For example, a Large widget can display four rooms and a Medium widget can display two additional rooms. The Page option uses the current widget size, so mixed sizes are easiest to configure with explicit selections.

Right-click the bulb → **Settings → Rooms** to choose a room and browse or search 40 system icons. Office defaults to a briefcase, with workspace and badge alternatives. Use **Automatic** to restore the Hue room type. Your selection applies to all copies and the floating panel, is saved locally by room ID and survives room renames.

## What the cards show

Room names and membership come from Hue. Pages use alphabetical order. A custom room selection takes precedence over the page number. Brightness comes from the Hue group when available, with the mean of active lamps as a fallback. A color gradient uses the points returned by the bridge in lamp order, with support for mirrored palettes. A soft color filter blends nearby stops across the width of each card to avoid narrow bands. White lights use an approximation of their color temperature. An off room keeps its palette for the next switch-on and uses a subtle tint over native macOS material. The Notification Center extension uses a native SwiftUI gradient and edge-aware corners. To check the app and last running widget version, open **Widget Status** in Settings. The shared Xcode scheme re-registers a newly signed Debug build automatically.

The gradient represents reported color stops. Screen gamut, lamp output, dynamic effects and the proprietary Hue app rendering can differ. The widget never writes scene colors when dimming. The companion listens for bridge events while running and asks WidgetKit for updates. Click a room name for a fresh reading in the panel.

## Privacy

No analytics, third-party packages or cloud service in the app. Discovery uses Bonjour. Credentials and a separate last confirmed room snapshot are stored locally in the shared Keychain. A widget marked **Saved** shows the last confirmed snapshot when live data is unavailable. Widget Status uses a local receipt containing only the version, time, status and number of displayed rooms. Room icon choices are stored separately in the same shared Keychain group, scoped to the bridge identity. Forgetting the bridge clears the credentials, snapshot, receipt and icon choices. If stream authentication fails, the app checks the pinned room API every 30 seconds until wake or relaunch. The app uses private IPv4 addresses, rejects HTTP redirects and pins the bridge certificate on first pairing. Pair on a trusted network after checking the bridge IP. Use a home VPN away from home. See [installation and security notes](INSTALL.md).

Philips Hue is a trademark of its respective owner. This project is unaffiliated with Signify.

## Mac App Store preparation

[Release checklist](docs/app-store/RELEASE.md) · [Store listing](docs/app-store/LISTING.md) · [Privacy policy](PRIVACY.md) · [Support](SUPPORT.md)
