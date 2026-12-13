#!/bin/bash
# Build, replace /Applications/Elplayer.app (never cp -R into it: that nests the bundle), relaunch.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
pkill -9 -x Elplayer 2>/dev/null || true
rm -rf /Applications/Elplayer.app
ditto build/Elplayer.app /Applications/Elplayer.app
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Elplayer.app
echo "Installed $(stat -f '%Sm' /Applications/Elplayer.app/Contents/MacOS/Elplayer)"
