# Changes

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
