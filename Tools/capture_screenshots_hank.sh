#!/usr/bin/env bash
#
# The same captures as capture_screenshots.sh, driven by Hank (see _shared/screenshots/hank-capture.sh):
# scenes, seeds and locales live in revela.shots.json.
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/hank-capture.sh"

BUNDLE_ID="com.blaineam.revela"
SCHEME="Revela"
PROJECT="Revela.xcodeproj"
DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M5):ipad-13"
)
SCENES_FILE="Tools/revela.shots.json"
XCODEGEN=1
UNINSTALL_FIRST=1   # a pristine container each run: stale demo rolls would sidestep seeding
hank_capture
