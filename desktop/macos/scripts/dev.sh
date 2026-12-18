#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
desktop/macos/scripts/build.sh --development
exec open -n "release/native/debug/Doros Native.app" --args --isolated
