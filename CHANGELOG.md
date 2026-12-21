# Changes

## 1.0.0 - Release candidate

- Use Hue Light Widget as the public product name; keep the production signing IDs unchanged.

- Add approved graphite three-bar app icon and macOS asset catalog.
- Prepare App Store metadata, privacy/support documentation and privacy manifest.
- Include MIT license in application resources.
- No changes to room control logic; distribution-signed testing remains pending.

## 0.4.0 - Room personalization

- Add Rooms settings with 40 searchable system icons, including briefcase, laptop and badge for offices.
- Store icon choices locally by room ID and bridge identity; automatic mode uses Hue room type.
- Share appearance choices across the menu bar panel and any number of widgets. Keep existing room selections and page configurations.
- Add tests for independent medium and large selections, icon persistence, system symbol availability and custom icon rendering.

## 0.3.3 - Reliable widget updates

- Refresh newly signed Debug builds automatically and stop surviving old extension processes by executable path.
- Use static, noninteractive sample cards in both gallery previews.
- Center the menu bar panel under its status item, clamped to the active display.
- Report the last running widget version and log command acknowledgements. Add command, preview and process-filter regression checks.
- Keep the proven 0.3.2 brightness control and TLS transport unchanged.

## 0.3.2 - Room brightness feedback

- Step by one visible dash and keep both buttons available during rapid reversals.
- Carry acknowledged steps across widget snapshots and remove duplicate delayed reloads.
- Read group brightness for both controls and retain lamp palettes.

## 0.3.1 - Segmented brightness and shared widget configuration

- Replace the Notification Center slider with ten clickable dashes and − / + controls. Keep the menu bar panel's continuous dimmer.
- Share HueRooms.ChooseRoomsPage and its room picker through one embedded framework. Verify both executables link it and the saved Swift type name resolves.
- Queue widget writes, reuse the pinned connection for the same pairing, and combine overlapping room refreshes. Sleep and unpairing still cancel outstanding refreshes.

## 0.3.0 - One configurable widget

- Combine Home and Pages into **Hue Rooms**, available in Medium and Large. Re-add former Home widgets once. Pages retains its identifier.
- Pick rooms in **Edit Widget** or leave the list empty for automatic paging. The picker uses the last synced rooms and makes no network requests.
- Use the same widget identity for gallery registration, refresh requests and installed widget counts.

## 0.2.1 - Widget startup

- Use a fixed gallery name, **Hue Rooms · Home**, to avoid a WidgetKit assertion when constructing the interpolated name on macOS 26.
- Exercise both widget configurations before checking the rendered cards in CI.

## 0.2.0 - New Notification Center widget

- Replace the previous registration with **Hue Rooms** using a static configuration. Remove the old widget once and add the new one. For an independently selectable page use **Hue Rooms · Pages**.
- Rebuild the timeline, snapshot reader, controls and cards. Fresh shared room data can populate the widget without a bridge request. Unavailable rooms show a status message.
- Use white room icons and labels, soft Hue color fields, a dark system material and concentric outside corners.
- Add **Widget Status** in Settings with the installed count, shared room count, last entry and a refresh action. Keep the existing panel, signing IDs and bridge pairing.
- Check page selection, control mapping, stale snapshots and rendered content on both macOS runners.

## 0.1.4 - Panel and widget updates

- Open a nonactivating dimmer panel from the menu bar. Only toggle it closed when it is actually presented.
- Follow the pointer during dragging, preserve the last drag sample and ignore stale per-lamp readings for up to two seconds after a successful write. Reload the widget even on an exact match.
- Render the widget with SwiftUI gradients and flexible rows. Reuse fresh confirmed room snapshots and log timeline status and row count without room names.
- Add macOS rendering checks for room names, symbols, dimmers and the empty-state message.

## 0.1.3 - Pinned event connections and widget recovery

- Apply the saved certificate pin to both session and task authentication challenges. Use a dedicated delegate for the event connection and fall back to pinned room reads every 30 seconds if stream authentication fails.
- Preserve the last confirmed room list in the shared Keychain. If the widget cannot reach the bridge, label the saved state and its age. Distinguish connection, certificate, Keychain and empty-page errors.
- Reduce the gradient image size per card. Keep the 0.1.1 widget identity and existing pairing.

## 0.1.2 - Bridge connection stability

- Separate the long-lived Hue event stream from short room and dimmer requests. Allow idle periods beyond two minutes, limit the initial handshake and renew the subscription every six hours.
- Back off on repeated failures and resync rooms after reconnecting. Suspend the listener during sleep and restart it on wake.
- Release the menu bar item explicitly on normal quit. Keep the existing widget identity and pairing.

## 0.1.1 - Notification Center visual refresh

- Give the WidgetKit extension a new kind and versioned gallery name to distinguish it from cached development builds. Remove the old widget and add **Hue Rooms 0.1.1** once. Bridge pairing stays unchanged.
- Render the system widget's gradient as one smoothly shaded, dithered image, with a subtle native inactive-card tint and separate edge-aware corners.
- Use the ultra-thin system material for the widget container. The companion panel retains its existing visuals.


- Soften room gradients with a width-relative color filter to blend narrow light-color bands.
- Use native macOS materials and fills for inactive room cards, and concentric corner shapes on macOS 26 and later.

## 0.1.0 - Development

- Added a paged Notification Center widget with room switches and click-to-set brightness.
- Added a menu bar panel with a continuous dimmer and separate settings.
- Added local v2 bridge discovery, button pairing, certificate pinning, Keychain sharing and event refresh.
- Added color conversion, gradient palettes, a signed local install script and Swift tests.
