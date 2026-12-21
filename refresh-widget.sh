#!/bin/bash
# Run after building and launching HueWidget, with Edit Widgets closed.
set -eu
cd "$(dirname "$0")"
id=com.github.denisua.HueWidget.rooms
path=$(pluginkit -m -A -D -vv -i "$id" | sed -n 's/^[[:space:]]*Path = //p')
if [[ -z "$path" || "$path" == *$'\n'* || "$path" != */HueWidget.app/Contents/PlugIns/HueRooms.appex || ! -d "$path" ]]; then
    echo "Expected one registered HueRooms extension. Check the paths below."
    pluginkit -m -A -D -vv -i "$id"
    exit 1
fi
info="$path/Contents/Info.plist"
for key in CFBundleShortVersionString CFBundleVersion; do
    expected=$(/usr/libexec/PlistBuddy -c "Print :$key" Config/HueRooms.plist)
    actual=$(/usr/libexec/PlistBuddy -c "Print :$key" "$info")
    if [[ "$expected" != "$actual" ]]; then
        echo "$key is $actual, expected $expected. Run HueWidget from Xcode first."
        exit 1
    fi
done
killall -u "$(id -un)" HueRooms 2>/dev/null || true
pluginkit -r "$path"
pluginkit -a "$path"
# Restart only this user's widget and notification hosts. Preserve all layouts.
for host in chronod NotificationCenter; do
    killall -u "$(id -un)" "$host" 2>/dev/null || true
done
pluginkit -m -A -D -v -i "$id"
