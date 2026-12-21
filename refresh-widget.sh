#!/bin/bash
# Refresh one signed HueWidget build, without clearing the user's widget layouts.
set -euo pipefail
cd "$(dirname "$0")"

# ps supplies the full executable path, unlike killall's process-name matching.
# Match the current user's exact executable (including paths containing spaces).
widget_pids() {
    local executable="$1" uid="$2"
    awk -v exe="$executable" -v owner="$uid" '
        $2 == owner {
            pid=$1
            sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "")
            if ($0 == exe || index($0, exe " ") == 1) print pid
        }'
}

if [[ "${1:-}" == --test-process-filter ]]; then
    widget_pids "$2" "$3"
    exit
fi

auto=false
if [[ "${1:-}" == --after-build ]]; then
    auto=true
    shift
fi
if [[ $# -gt 1 ]]; then
    echo "Usage: bash refresh-widget.sh [HueWidget.app]" >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    app="$1"
    path="$app/Contents/PlugIns/HueRooms.appex"
else
    id=com.github.denisua.HueWidget.rooms
    path=$(pluginkit -m -A -D -vv -i "$id" | sed -n 's/^[[:space:]]*Path = //p')
    if [[ -z "$path" || "$path" == *$'\n'* || "$path" != */HueWidget.app/Contents/PlugIns/HueRooms.appex ]]; then
        echo "Expected one registered HueRooms extension. Specify the built HueWidget.app." >&2
        exit 1
    fi
    app="${path%/Contents/PlugIns/HueRooms.appex}"
fi
app=$(cd "$app" && pwd -P)
path="$app/Contents/PlugIns/HueRooms.appex"
info="$path/Contents/Info.plist"
executable="$path/Contents/MacOS/HueRooms"
test -f "$executable"
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$2"; }
id=$(plist CFBundleIdentifier "$info")
[[ "$id" == "$(plist CFBundleIdentifier "$app/Contents/Info.plist").rooms" ]]
for key in CFBundleShortVersionString CFBundleVersion; do
    expected=$(plist "$key" Config/HueRooms.plist)
    actual=$(plist "$key" "$info")
    [[ "$expected" == "$actual" && "$actual" == "$(plist "$key" "$app/Contents/Info.plist")" ]] || {
        echo "$key mismatch: expected $expected, widget has $actual. Build HueWidget first." >&2
        exit 1
    }
done
# Only change registration for a signed, valid app. Unsigned CI builds skip this action.
codesign --verify --deep --strict "$app"
registered=$(pluginkit -m -A -D -vv -i "$id" | sed -n 's/^[[:space:]]*Path = //p')
if [[ -n "$registered" && "$registered" != "$path" ]]; then
    echo "Another registration exists for $id. Refusing to replace a different app:" >&2
    printf '%s\n' "$registered" >&2
    exit 1
fi
uid=$(id -u)
processes() { ps -ww -axo pid=,uid=,command= | widget_pids "$executable" "$uid"; }
# Repeat the path/owner check immediately before sending a signal.
stop_extension() {
    local pid
    for pid in $(processes); do
        if processes | grep -qx "$pid"; then
            kill -TERM "$pid" 2>/dev/null || true
        fi
    done
    for attempt in 1 2 3 4 5; do
        [[ -n "$(processes)" ]] || return 0
        sleep 0.2
    done
    for pid in $(processes); do
        if processes | grep -qx "$pid"; then
            echo "Stopping surviving HueRooms PID $pid"
            kill -KILL "$pid" 2>/dev/null || true
        fi
    done
    sleep 0.2
    [[ -z "$(processes)" ]]
}

# Fingerprint the entire signed product, including the embedded extension.
# The stamp lives outside the signed app and changes even for a same-version rebuild.
signature=$(codesign -d --verbose=4 "$app" 2>&1 | sed -n 's/^CDHash=//p')
test -n "$signature"
stamp="${app%/*}/.HueWidget-widget-registration"
if $auto && [[ "$registered" == "$path" && -f "$stamp" && "$(cat "$stamp")" == "$signature" ]]; then
    echo "Widget registration is already current."
    exit 0
fi
if [[ "$registered" == "$path" ]]; then pluginkit -r "$path"; fi
# Restore registration even if stopping the old process fails.
if ! stop_extension; then
    pluginkit -a "$path"
    echo "HueRooms did not stop. Close the widget gallery and retry." >&2
    exit 1
fi
pluginkit -a "$path"
# Only on a new signed build or a manual refresh. No other widget data is deleted.
for host in chronod NotificationCenter; do
    killall -u "$(id -un)" "$host" 2>/dev/null || true
done
pluginkit -m -A -D -v -i "$id"
printf '%s\n' "$signature" > "$stamp"
echo "Registered Hue Rooms $(plist CFBundleShortVersionString "$info")"
