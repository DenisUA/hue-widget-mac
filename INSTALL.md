# Install on your Mac

## Requirements

- macOS 14 or later, full Xcode 16 or later compatible with your macOS version, and a signing team set up in Xcode → Settings → Accounts. HueWidget and HueRooms need the same team and Keychain Sharing. The shared HueRoomKit framework uses neither a separate pairing nor its own Keychain group. Availability depends on your provisioning profile.
- A square Hue Bridge with current firmware and at least one room in Philips Hue. The original round v1 bridge is unsupported.
- Access from the Mac to the bridge on TCP 443. A DHCP reservation helps when moving between Wi-Fi and VPN.

## Local build

Open Xcode once and finish installing its components. Use the 10-character Apple Developer Team ID in place of YOURTEAMID. Keep the same ID when updating.

```sh
git clone https://github.com/DenisUA/hue-widget-mac.git
cd hue-widget-mac
bash install.sh YOURTEAMID
```

The installer runs xcodebuild with automatic provisioning, verifies the signed bundle and opens the app in ~/Applications. Xcode may register the two bundle IDs and prepare profiles for your team. No sudo or downloaded executable is needed.

Alternatively, open HueWidget.xcodeproj. Set the project build setting HUE_ID to your own unique reverse-DNS identifier. Select the same signing team under Signing & Capabilities for both HueWidget and HueRooms. Keep the bundle IDs based on HUE_ID so both targets share the same keychain group. Run the HueWidget scheme on My Mac. If signing fails, check the account, profiles and keychain entitlement in both targets.

**Migrating from a Personal Team build:** the default Xcode bundle identifier for App Store distribution is now `me.fasterthanlight.huewidget` (FTL). Use your own HUE_ID for independent development. A change of bundle ID or signing team requires pairing again and replacing old widgets. The local install script continues to use its own team-specific identifier.

## Pair and add the widget

1. Allow Local Network access when macOS asks. Settings opens automatically on first launch. Right-click the bulb to reopen it.
2. Check the discovered bridge address against the Hue app or your router. You can type its private IPv4 address if discovery does not cross VLANs.
3. On your trusted home network press the physical link button and click **Pair** promptly. Choose **Show Rooms** and verify the cards.
4. Click the clock → Edit Widgets → search for **Hue Rooms**. Add **Hue Rooms** in Medium (up to two rooms) or Large (up to four). Allow local network access for the widget if prompted.
5. Click the first and last dashes to set 10% and 100%. Use − and + for ten-point steps. The last step down turns the room off. Click a room name for continuous dimming in the panel.
6. Right-click **Hue Rooms** → **Edit Widget**. Choose **Rooms** to show only those rooms in selection order. Clear the selection to use **Page** again. Page 1 shows the first two or four rooms. Add another copy with Page 2 for the next group. If the picker is empty, open **Show Rooms** once to refresh the local room list. For mixed widget sizes, use explicit selections to avoid overlapping pages.
7. Right-click the bulb → **Settings → Rooms**, select a room, then select an icon or search the library. **Automatic** restores the Hue room type. Your choice is shared by every widget. **General** contains Launch at login and Widget Status.

## Away from home

Pair at home first. With the Mac using a phone hotspot, connect WiFiman Desktop to [UniFi Teleport](https://help.ui.com/hc/en-us/articles/5246403561495-UniFi-Gateway-Teleport-VPN) or use another routed home VPN. Allow the VPN subnet to reach the saved bridge IP on TCP 443. Leave the bridge off the public internet. A phone VPN alone may not carry tethered Mac traffic.

Click the bulb to refresh after connecting. If the panel works and the widget still shows old data, allow time for WidgetKit to refresh. Verify that your VPN routes the bridge address, particularly when two networks use the same subnet. This build does not sign into Hue cloud services.

## Maintenance

- Version 0.3.1 updates the Xcode project. If you have local signing edits, back up the project file with `git stash push -m "Local Hue signing" -- HueWidget.xcodeproj/project.pbxproj` before pulling. Re-select the same Team for HueWidget and HueRooms in Xcode. Keep the new project structure when reapplying any custom settings. Clean the build folder, then run the app. If a widget still uses a stale configuration, remove and re-add just that widget.
- Updating an address through **Update IP** preserves the pinned certificate. A replacement bridge or certificate change requires explicit pairing again. Verify the new address and device first.
- **Forget** removes the local Keychain credentials, room snapshot and icon choices. Revoke the application separately on the bridge if needed. Do not paste keys or unredacted bridge responses into issues.
- To update, quit via the panel context menu, run `git pull --ff-only` in this checkout and repeat the install command. The previous app is moved under .build/Xcode.
- When upgrading from **Hue Rooms · Home** or 0.1.x, remove that widget and add **Hue Rooms** once after launching the update. Existing **Hue Rooms · Pages** widgets keep their configuration identifier. Keep the same app bundle identifier and signing team to preserve pairing. If you already use Xcode, run the **HueWidget** scheme on **My Mac** after pulling the changes. The script uses a different bundle identifier.
- If there are no cards, right-click the bulb and use **Widget Status**. Compare the app, shared cache and installed widget counts. **Last widget entry** shows what the extension most recently prepared, not whether macOS displayed it. Choose **Refresh Widget** to request another update.
- Since 0.3.3 the shared HueWidget Xcode scheme refreshes the signed Debug widget after a new build, before the app launches. It compares the signed build fingerprint, stops old HueRooms processes by exact executable path and re-registers the extension. The installer also refreshes its installed app. The script does not delete widget layouts, caches or pairing.
- If Widget Status reports an old extension version, close Edit Widgets and run `bash refresh-widget.sh` for the default Xcode bundle ID, or `bash refresh-widget.sh /path/to/HueWidget.app` for another signed build. It rejects ambiguous registrations. The current user's notification and widget hosts restart briefly on a refresh.
- For debugging, run `log stream --style compact --predicate 'subsystem == "HueWidget"'`. Board and Gallery messages include the running version; Control messages report acknowledged or failed commands without exposing Hue credentials. TCP resets during idle connection closure may be logged by macOS even when subsequent requests succeed.
- If the gallery still shows the old name after rebuilding and running the HueWidget scheme, check for multiple registered extension copies: `pluginkit -m -A -D -v -i me.fasterthanlight.huewidget.rooms` (substitute your own bundle identifier if changed). Quit/delete obsolete app copies only after identifying their paths.
- To remove, disable launch at login, forget the bridge, remove the widget, quit and delete ~/Applications/HueWidget.app.

## Development checks

```sh
swift test
xcodebuild -project HueWidget.xcodeproj -scheme HueWidget -configuration Release -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

The Swift package exercises the core and companion. The Xcode project builds the embedded WidgetKit extension. Unsigned builds are for compilation checks only. Real pairing and the shared Keychain require the signed installation.
