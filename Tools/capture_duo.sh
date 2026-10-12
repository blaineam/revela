#!/usr/bin/env bash
#
# Captures Revela on the iPhone Duo: the COVER panel (1398x2034) and the INNER panel
# (2853x2007, landscape when unfolded) — App Store slot APP_IPHONE_DUO. Mirrors the iPhone leg of
# Tools/capture_screenshots.sh (same -RVRoute scenes, RVDemo bundled-art seeding, permission
# grants); each scene is captured ONLY on the panel DUO_PLAN (.local-screenshots.conf) assigns it.
#
# PRECONDITION: two booted iPhone Duo simulators, one folded (cover live) and one unfolded (inner
# live). A fresh boot always comes up folded and the fold cannot be scripted, so unfold one in
# Xcode's device hub once; this script never boots, reboots or shuts a Duo sim down (that would
# drop the posture). Unlike the iPhone rig there is no system-language reboot: locales ride
# launch arguments only (cap_locale_args).
#
# Output: screenshots/iphone-duo-cover/ and screenshots/iphone-duo-inner/ (+ <locale>/ when CAP_LOCALES set).
# Usage: ./Tools/capture_duo.sh   (CAP_SKIP_CLEAN=1 keeps existing frames)
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blaineam.revela"
ROUTE_FLAG="RVRoute"
export CAP_APP_NAME="Revela"
export CAP_STATUSBAR_STRIP=0.03
OUT_DIR="$PROJECT_ROOT/screenshots"

# file|route — same eight scenes as capture_screenshots.sh
SCENES=(
    "01-studio|studio"
    "02-fridge|fridge"
    "03-camera|camera"
    "04-shelf|shelf"
    "05-envelope|envelope"
    "06-stack|stack"
    "07-lab|lab"
    "08-theater|theater"
)

# shellcheck disable=SC1091
source "$PROJECT_ROOT/.local-screenshots.conf"
plan_posture() { local e; for e in "${DUO_PLAN[@]}"; do [ "${e%%:*}" = "$1" ] && { echo "${e##*:}"; return; }; done; }

xcodegen generate > /dev/null
cap_duo_prepare "Revela.xcodeproj" "Revela" "$BUNDLE_ID" "$HOME/Library/Developer/Xcode/DerivedData/revela-shots-duo"

for POSTURE in cover inner; do
    U="$(cap_duo_udid "$POSTURE")"
    # Deterministic, PII-free demo content (bundled art only); pre-grant permissions so no dialog photobombs.
    cap_seed_bool "$U" "$BUNDLE_ID" RVDemo true
    for svc in camera microphone photos; do
        xcrun simctl privacy "$U" grant "$svc" "$BUNDLE_ID" || true
    done
    [ "${CAP_SKIP_CLEAN:-0}" = 1 ] || rm -rf "$OUT_DIR/iphone-duo-$POSTURE"
    mkdir -p "$OUT_DIR/iphone-duo-$POSTURE"
done

capture_locale() {  # capture_locale <locale or "" for the English base>
    local locale="$1" entry file route nn posture udid dir
    echo "  — ${locale:-en-US}"
    for entry in "${SCENES[@]}"; do
        IFS='|' read -r file route <<<"$entry"
        nn="${file%%-*}"; posture="$(plan_posture "$nn")"
        [ -n "$posture" ] || { echo "  ✗ $file is not in DUO_PLAN" >&2; return 1; }
        udid="$(cap_duo_udid "$posture")"
        dir="$OUT_DIR/iphone-duo-$posture"; [ -n "$locale" ] && dir="$dir/$locale"; mkdir -p "$dir"
        cap_terminate_foreign "$udid" "$BUNDLE_ID"
        if [ -n "$locale" ]; then
            CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$locale")" cap_launch "$udid" "$BUNDLE_ID" "$route" "$ROUTE_FLAG"
        else
            CAP_EXTRA_LAUNCH_ARGS="" cap_launch "$udid" "$BUNDLE_ID" "$route" "$ROUTE_FLAG"
        fi
        cap_duo_shot "$posture" "$dir/$file.png" 4
    done
}

capture_locale ""
for LOCALE in $(cap_locales); do capture_locale "$LOCALE"; done
for POSTURE in cover inner; do xcrun simctl terminate "$(cap_duo_udid "$POSTURE")" "$BUNDLE_ID" >/dev/null 2>&1 || true; done
echo "✓ Duo captures: $OUT_DIR/iphone-duo-{cover,inner}"
