#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
exe='/Users/test/My Project/HueWidget.app/Contents/PlugIns/HueRooms.appex/Contents/MacOS/HueRooms'
actual=$(bash refresh-widget.sh --test-process-filter "$exe" 501 <<ROWS
  10 501 $exe -LaunchArguments abc
  11 501 $exe
  12 502 $exe
  13 501 ${exe}Other
  14 501 /bin/bash -c echo $exe
  15 501 /Other/HueRooms
ROWS
)
[[ "$actual" == $'10\n11' ]]
bash -n refresh-widget.sh install.sh
echo "Widget process filter passed (owner, full path, launch arguments, and spaces)"
