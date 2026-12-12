#!/bin/bash
# Pubblica su GitHub la versione scritta in build.sh. Richiede: gh auth login
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh
ditto -c -k --keepParent HostsSwap.app HostsSwap-arm64.zip
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' HostsSwap.app/Contents/Info.plist)
gh release create "v$version" HostsSwap-arm64.zip \
  --title "HostsSwap $version" --notes "Per Mac Apple Silicon, macOS 13 o successivo."
