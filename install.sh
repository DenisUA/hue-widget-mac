#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
    echo "Run this on your Mac with Xcode installed." >&2
    exit 1
fi
if [[ $# -ne 1 || ! "$1" =~ ^[A-Z0-9]{10}$ ]]; then
    echo "Usage: bash install.sh YOURTEAMID   (10 characters from Xcode)" >&2
    exit 2
fi
team="$1"
id="local.huewidget.t$team"
target="$HOME/Applications/HueWidget.app"
build="$PWD/.build/Xcode"
xcodebuild -project HueWidget.xcodeproj -scheme HueWidget -configuration Release \
    -destination 'platform=macOS' -derivedDataPath "$build" -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$team" HUE_ID="$id" build
source_app="$build/Build/Products/Release/HueWidget.app"
test -d "$source_app/Contents/PlugIns/HueRooms.appex"
codesign --verify --deep --strict "$source_app"
mkdir -p "$HOME/Applications"
if [[ -e "$target" ]]; then
    current=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target/Contents/Info.plist")
    [[ "$current" == "$id" ]] || { echo "Another app is already installed at $target." >&2; exit 3; }
    if pgrep -x HueWidget >/dev/null; then
        echo "Quit Hue Light Widget from the panel's context menu and run this command again." >&2
        exit 4
    fi
    mv "$target" "$build/Previous-$(date +%s).app"
fi
ditto "$source_app" "$target"
bash refresh-widget.sh "$target"
open "$target"
