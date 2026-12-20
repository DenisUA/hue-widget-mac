# Changes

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
