# Hue Light Widget Privacy Policy

Last updated: 21 Dec 2026

Hue Light Widget is an independent macOS application maintained by the Hue Light Widget project (DenisUA on GitHub). This policy describes the app and its Notification Center extension.

## Information processed on your Mac

Hue Light Widget discovers compatible bridges through Bonjour on your local network, or uses the private IPv4 address you enter. When you pair, the app requests an application key from your bridge. It stores the bridge address, application key and certificate fingerprint in the macOS Keychain shared with its widget extension.

To show and control your lights, the app reads room and light identifiers, room names and membership, power status, brightness, available color information, and related bridge resource data. The latest confirmed room snapshot, assigned room icons and local widget diagnostics (version, timestamp, status and room count) are retained in the shared Keychain. The app and extension also use local preferences for version tracking and recent brightness commands. Widget selections and login-item preferences are managed using macOS.

## How information is used and shared

The app sends lighting requests directly to the paired bridge, including the pairing key needed to authorize requests. It uses HTTPS, pins the bridge certificate on initial pairing, and rejects a certificate mismatch on later connections. Initial pairing relies on a trusted network and verification of the address by the user.

There is no developer-operated backend, account system, advertising, tracking, analytics SDK or third-party software library in the app. The developer does not receive the bridge key, room names, lighting history, or other information processed by the app during ordinary use. No information is sold or shared with advertising or analytics providers.

If you choose to use a VPN, it is provided and configured separately; its own privacy practices apply. The app does not connect to the Hue cloud service. Philips Hue hardware, macOS, App Store services and optional external websites are governed by their respective providers' policies. Clicking a support or privacy link opens your browser.

## Retention and control

Pairing information and the latest saved room snapshot are retained locally until you forget or replace the bridge. Recent command preferences may remain locally in the app or widget's preferences; the widget only uses recent command records for a short period. The app does not maintain a cloud copy or a history of your lighting activity.

You can disconnect by opening Hue Light Widget Settings > Hue Bridge > Forget. This removes stored pairing credentials, the room snapshot, room icon choices and the widget receipt from the app's shared Keychain. Revoke the corresponding application access on your bridge separately if needed. Removing widgets deletes their configured placements; disable Launch at login if desired. macOS also lets you revoke Local Network permission in System Settings.

Before uninstalling, forget the bridge and remove the widgets. Local system preferences or logs may persist under macOS retention rules.

## Support

If you voluntarily communicate with the developer by email or through GitHub, we use the information you provide to respond to your request. Public issues can be seen by other people and are subject to GitHub's privacy practices. Do not post bridge keys, private addresses, room names or unredacted diagnostic files. You can request removal of information you supplied by contacting the maintainer; public GitHub content is subject to GitHub's own controls and retention.

Support and privacy requests: hobbies.glides-2z@icloud.com. See also https://github.com/DenisUA/hue-widget-mac/blob/main/SUPPORT.md

## Changes

Changes to this policy will appear on this page with an updated date.
