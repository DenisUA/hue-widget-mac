# App Review information

Draft notes for App Store Connect. Do not submit until the physical demonstration video is available and the distribution-signed build is tested.

## Notes for reviewer (copy-ready after attaching video)

Hue Light Widget is a native macOS menu bar application with an embedded WidgetKit extension. It controls Philips Hue lights via the local Hue Bridge API. The app has no account, login, subscription, or developer-operated backend.

Required equipment: a square Philips Hue Bridge with current firmware, at least one configured room and compatible lights on a network reachable by the review Mac. A private IPv4 address is required. The original round bridge is not supported.

1. Launch Hue Light Widget. Locate the lightbulb in the menu bar. On first launch the Settings window opens.
2. Grant Local Network access if prompted. In the Hue Bridge tab, select the discovered bridge or enter its private IPv4 address.
3. Press the physical link button on the bridge and click Pair. Select Show Rooms.
4. In the menu bar panel, toggle a room and drag its brightness slider. The physical lights respond to the commands.
5. Open Notification Center > Edit Widgets, search for Hue Rooms, and add the medium or large widget. Exit editing mode.
6. Use the power switch, the minus and plus controls and the ten brightness marks. Right-click the widget > Edit Widget to choose specific rooms. Add a second widget to demonstrate independent room configurations.
7. Right-click the menu bar lightbulb > Settings > Rooms to change the icon for a room. General contains optional Launch at login and Widget Status.

The widget uses public WidgetKit and App Intents APIs. Continuous brightness dragging is provided in the companion panel, not Notification Center. Widget refresh timing is controlled by macOS.

The app and extension use a shared Keychain access group and outgoing network entitlement. No public internet bridge connection or account credentials are needed. Pairing uses HTTPS and first-use certificate pinning; subsequent requests require the same fingerprint.

A physical-device pairing and control demonstration is attached. Please contact the App Review contact if you need additional hardware access or a review session. No real household bridge credentials are supplied.

## App Review contact (enter privately in App Store Connect)
- First name / last name: account holder or nominated reviewer contact.
- Email and phone: owner to provide.
- Sign-in required: No.
- Attachment: physical Mac + Hue Bridge + lamps video (not yet recorded).
- No sample credentials: there is no app account.

## Hardware video shot list (roughly 1–2 minutes)

Record with a phone, showing your Mac display, physical square bridge and at least one visible light. Do not rely on a screen recording alone. Use a fresh installation or an intentionally unpaired test Mac. Hide sensitive desktop notifications, credentials and identifiable household details.

1. Launch the app, show the pairing window and physical bridge.
2. Press its link button, then click Pair. Show room discovery and successful pairing.
3. Open the menu bar panel; turn a room on/off and drag brightness while the actual lamp is visible.
4. Add Hue Rooms in Notification Center; leave Edit Widgets mode, then tap plus/minus and power while demonstrating the physical light.
5. Add another widget, select distinct rooms and change a room icon in Settings.
6. Show the independent widgets and physically changing lights.

If direct review hardware access is impractical, ask App Review whether the video is sufficient. A fully functional, clearly labeled offline demo mode can be developed for reviewers if needed; the current gallery preview is not an interactive demo.
