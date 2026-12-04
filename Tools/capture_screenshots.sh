#!/usr/bin/env bash
#
# Captures App Store-ready PNGs of Revela from the iPhone 17 Pro Max and
# iPad Pro 13" simulators. Demo state is seeded via launch defaults (all
# bundled art — no user data, no PII); -RVRoute drives each scene, and the
# simulator's finder stub stands in for the camera.
#
# Boilerplate lives in ../_shared/screenshots/capture-lib.sh; this script
# only declares devices and scenes. Framing + ASC upload happen in the
# shared update-screenshots.sh pipeline.
#
# Usage: ./Tools/capture_screenshots.sh

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blaineam.revela"
SCHEME="Revela"
PROJECT="Revela.xcodeproj"
ROUTE_FLAG="RVRoute"

# iPadOS prints the foreground app's own name in the status bar; naming it here
# keeps the shared status-bar guard focused on OTHER apps' breadcrumbs.
export CAP_APP_NAME="Revela"
# The lab scene draws a nav back-chevron high enough to enter the default 6%
# OCR band — narrow it (Kern precedent).
export CAP_STATUSBAR_STRIP=0.03

DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M5):ipad-13"
)

OUT_DIR="${SHOTS_OUT:-$PROJECT_ROOT/screenshots}"

echo "==> Generating Xcode project"
xcodegen generate > /dev/null

for entry in "${DEVICES[@]}"; do
    DEVICE_NAME="${entry%%:*}"
    OUTPUT_KEY="${entry##*:}"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    rm -rf "$DEVICE_OUT"

    echo ""
    echo "==> $DEVICE_NAME"
    UDID="$(cap_resolve_udid "$DEVICE_NAME")"
    echo "  UDID: $UDID"
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"

    echo "  Building…"
    # Pristine container each run — stale demo rolls would sidestep seeding.
    xcrun simctl uninstall "$UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "/tmp/revela-shots-dd-$OUTPUT_KEY"

    seed_bool() { cap_seed_bool "$UDID" "$BUNDLE_ID" "$1" "$2"; }
    launch()    { cap_launch    "$UDID" "$BUNDLE_ID" "$1" "$ROUTE_FLAG"; }
    shot()      { sleep 2.2; cap_screenshot "$UDID" "$SCENE_OUT/$1.png"; }

    # Deterministic, PII-free demo content (bundled art only).
    seed_bool RVDemo true

    # Pre-grant permissions so no system dialog photobombs a scene.
    for svc in camera microphone photos; do
        xcrun simctl privacy "$UDID" grant "$svc" "$BUNDLE_ID" || true
    done

    # 1. The studio — the mint fridge, the neon, the room
    # Full store scene set, replayable per locale (extra launch args ride
    # via CAP_EXTRA_LAUNCH_ARGS in cap_launch; SCENE_OUT is the output dir).
    capture_scenes() {
    launch "studio";   shot "01-studio"
    # 2. The fridge open — twelve stocks on the shelves
    launch "fridge";   shot "02-fridge"
    # 3. Behind the finder — the camera body (sim finder stub)
    launch "camera";   shot "03-camera"
    # 4. The shelf — boxes, envelope, hourglass down the corridor
    launch "shelf";    shot "04-shelf"
    # 5. Reveal day — the envelope, addressed to you
    launch "envelope"; shot "05-envelope"
    # 6. The prints — flick through a developed box
    launch "stack";    shot "06-stack"
    # 7. The Lab — the earned darkroom, a negative on the bench
    launch "lab";      shot "07-lab"
    # 8. Projector night — the home theater
    launch "theater";  shot "08-theater"
    }

    SCENE_OUT="$DEVICE_OUT"
    capture_scenes

    # Localized store sets (CAP_LOCALES=big8): the FULL scene list per listing
    # locale into <rawKey>/<locale>/ on every device leg — these become each
    # locale's App Store screenshots after framing.
    if [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            export CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$LOCALE")"
            SCENE_OUT="$DEVICE_OUT/$LOCALE"
            mkdir -p "$SCENE_OUT"
            capture_scenes
        done
        unset CAP_EXTRA_LAUNCH_ARGS
        SCENE_OUT="$DEVICE_OUT"
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/* 2>/dev/null || true
