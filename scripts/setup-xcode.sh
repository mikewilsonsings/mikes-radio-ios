#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen not found. Install via: brew install xcodegen"
  exit 1
fi

xcodegen generate
echo "Generated MikesRadio.xcodeproj — opening in Xcode..."
if command -v open >/dev/null 2>&1; then
  open MikesRadio.xcodeproj
fi
