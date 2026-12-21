# Hue Light Widget Support

Hue Light Widget is an independent macOS lighting controller for compatible Philips Hue hardware. It is not affiliated with Philips Hue or Signify.

## Getting started

1. Install Hue Light Widget from the Mac App Store once released, then open it from Applications. A lightbulb appears in your menu bar.
2. Allow Local Network access if prompted. In Settings > Hue Bridge, check the discovered bridge address or enter its private IPv4 address.
3. Press the physical link button on your square Hue Bridge, then select **Pair**.
4. Select **Show Rooms**. Click the menu bar lightbulb for continuous brightness control.
5. Open Notification Center, select **Edit Widgets**, find **Hue Rooms**, and add a medium or large widget. In Edit Widget, choose the rooms for that copy.
6. Right-click the lightbulb, then open **Settings > Rooms** to personalize icons.

## Frequently asked questions

**Can I control more than four rooms?** Yes. Add multiple widgets with independent room selections, or use the menu bar panel.

**Why does Notification Center use brightness marks instead of a slider?** Its controls are buttons that change brightness in ten-percent steps. Use the menu bar panel for continuous dimming.

**Why are room colors or state sometimes different?** The displayed colors approximate available bridge data. macOS schedules widget updates. Open the menu bar panel to request a fresh reading. A Saved indicator means the widget is displaying its last confirmed snapshot.

**My bridge is not found.** Verify the Mac and bridge can reach one another on your network, ensure Local Network permission is allowed, and enter the bridge's private IPv4 address manually. Only the square bridge with current firmware is supported, not the round first-generation bridge.

**Can I control lights from outside my home?** A separately configured routed home VPN may work. Pair while at home first. Hue cloud login is not included. Never expose the bridge directly to the public internet.

**The widget is not updating.** Open Settings > General > Widget Status, then choose Refresh Widget. Check the bridge connection and the displayed version. Remove and re-add the affected widget if necessary. Store users do not need Xcode or the developer refresh script.

**How do I disconnect or delete my local data?** Open Settings > Hue Bridge > Forget and confirm. You can also revoke app access on the bridge. See the [Privacy Policy](PRIVACY.md).

## Contact and feedback

- Email: [hobbies.glides-2z@icloud.com](mailto:hobbies.glides-2z@icloud.com) (private support and privacy requests).
- [Open a support issue](https://github.com/DenisUA/hue-widget-mac/issues)
- [Source code and documentation](https://github.com/DenisUA/hue-widget-mac)
- [Privacy Policy](PRIVACY.md)

When reporting a bug, include your macOS version, app version, bridge model, and steps to reproduce. Redact personal information, IP addresses and credentials. GitHub issues are public. Do not share your bridge application key.

