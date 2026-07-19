#!/usr/bin/env bash
#
# record_walkthrough.sh — records a silent, scene-by-scene screen capture of
# Revela from the iPhone 17 Pro Max simulator, then stitches the clips into a
# single draft walkthrough movie.
#
# This is the capture half of docs/WALKTHROUGH.md. It produces a ROUGH CUT with
# no narration, no music, and no titles — something to review, re-time, and then
# re-record or narrate. It is deliberately not an App Store preview: previews
# have their own hard requirements (see docs/WALKTHROUGH.md § App Store preview).
#
# It reuses the same demo seeding as Tools/capture_screenshots.sh — RVDemo
# seeds bundled art only, so nothing personal is ever on screen, and -RVRoute
# drives each scene directly.
#
# Usage:
#   ./Tools/record_walkthrough.sh                  # all scenes, then stitch
#   SCENES="studio fridge camera" ./Tools/record_walkthrough.sh
#   DWELL=8 ./Tools/record_walkthrough.sh          # longer hold per scene
#   SKIP_BUILD=1 ./Tools/record_walkthrough.sh     # reuse the installed build
#
# Output: build/walkthrough/
#   clips/<n>-<scene>.mov   per-scene clips
#   revela-walkthrough-draft.mp4   the stitched rough cut
#
# ── A note on code signing ────────────────────────────────────────────────────
# The shared capture library builds with CODE_SIGNING_ALLOWED=NO. That has bitten
# other apps here: anything that reads a keychain identity fails outright in an
# unsigned build, and the failure is total rather than partial, so the capture
# looks "broken" for reasons that have nothing to do with the capture.
#
# Revela was checked for this and is clear — there are no Keychain/SecItem calls
# anywhere in Revela/Sources, so the unsigned simulator build exercises every
# flow in this script faithfully. If Revela ever gains a keychain-backed feature
# (accounts, purchases restored via a keychain identity, an encrypted store) and
# you want it on camera, set SIGNED=1 below to build with signing enabled.
# The same caveat applies to Tools/capture_screenshots.sh.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blaineam.revela"
SCHEME="Revela"
PROJECT="Revela.xcodeproj"
ROUTE_FLAG="RVRoute"
DEVICE_NAME="${DEVICE_NAME:-iPhone 17 Pro Max}"

OUT_DIR="$PROJECT_ROOT/build/walkthrough"
CLIP_DIR="$OUT_DIR/clips"
DERIVED="$PROJECT_ROOT/.build-walkthrough"

# Scene order = the story order in docs/WALKTHROUGH.md.
SCENES="${SCENES:-studio fridge camera shelf envelope stack lab theater}"
DWELL="${DWELL:-6}"          # seconds of usable footage kept per scene
SETTLE="${SETTLE:-5}"        # seconds to let the app launch and settle BEFORE recording
SIGNED="${SIGNED:-0}"        # 1 = build signed (only needed for keychain features)

mkdir -p "$CLIP_DIR"

# SKIP_BUILD=1 also skips xcodegen. `xcodegen generate` rewrites
# Revela.xcodeproj, so never run it while someone else is working the tree —
# set SKIP_BUILD=1 and film whatever is already installed.
if [ "${SKIP_BUILD:-0}" != "1" ]; then
    echo "==> Generating Xcode project"
    xcodegen generate > /dev/null
fi

# UDID=… films an existing simulator instead of resolving one by name.
# APP_PATH=… installs an already-built .app (pairs with SKIP_BUILD=1).
if [ -n "${UDID:-}" ]; then
    echo "==> Using simulator $UDID (explicit)"
else
    echo "==> $DEVICE_NAME"
    UDID="$(cap_resolve_udid "$DEVICE_NAME")"
fi
echo "  UDID: $UDID"
cap_boot "$UDID"
cap_clean_statusbar "$UDID"

if [ "${SKIP_BUILD:-0}" = "1" ] && [ -n "${APP_PATH:-}" ]; then
    echo "  Installing prebuilt $APP_PATH"
    xcrun simctl install "$UDID" "$APP_PATH"
elif [ "${SKIP_BUILD:-0}" != "1" ]; then
    echo "  Building…"
    xcrun simctl uninstall "$UDID" "$BUNDLE_ID" > /dev/null 2>&1 || true
    if [ "$SIGNED" = "1" ]; then
        # Signed build — only required if a flow you are filming touches the
        # keychain. Uses the shared library's build but re-enables signing.
        mkdir -p "$DERIVED"
        xcodebuild -project "$PROJECT" -scheme "$SCHEME" -sdk iphonesimulator \
            -destination "platform=iOS Simulator,id=$UDID" -configuration Debug \
            -derivedDataPath "$DERIVED" build > "$DERIVED/build.log" 2>&1 \
            || { echo "  signed build failed:"; tail -40 "$DERIVED/build.log"; exit 1; }
        APP="$(find "$DERIVED/Build/Products" -maxdepth 2 -name '*.app' | head -1)"
        xcrun simctl install "$UDID" "$APP"
    else
        cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" "$DERIVED"
    fi
fi

# Deterministic, PII-free demo content (bundled art only) — same seed the
# screenshot harness uses, so the video and the App Store shots agree.
cap_seed_bool "$UDID" "$BUNDLE_ID" RVDemo true

for svc in camera microphone photos; do
    xcrun simctl privacy "$UDID" grant "$svc" "$BUNDLE_ID" || true
done

# record_scene <index> <route>
#
# Ordering matters, and the obvious ordering is wrong. Two things bite:
#
#   1. `simctl launch` returns as soon as the process is spawned, not when the
#      first frame is on screen. Recording before launching therefore banks
#      several seconds of springboard at the head of every clip.
#   2. `simctl io recordVideo` does not stop promptly on SIGINT — it finalises
#      on its own schedule, so clip length is not something you can control by
#      when you signal. Measured overshoot ranged from 3 to 35 seconds.
#
# So: launch first, let the scene settle, THEN record; and afterwards trim each
# clip to exactly DWELL seconds rather than trusting the stop to be timely.
# SIGINT (never SIGTERM/SIGKILL) is still required — a killed recording has no
# moov atom and will not play.
record_scene() {
    local idx="$1" route="$2"
    local raw="$CLIP_DIR/.$(printf '%02d' "$idx")-$route.raw.mov"
    local clip="$CLIP_DIR/$(printf '%02d' "$idx")-$route.mov"
    rm -f "$raw" "$clip"
    echo "  ● $route → $(basename "$clip")"

    # 1. Launch and let the scene finish animating in.
    cap_launch "$UDID" "$BUNDLE_ID" "$route" "$ROUTE_FLAG"
    sleep "$SETTLE"

    # 2. Record.
    xcrun simctl io "$UDID" recordVideo --codec h264 --mask black --force "$raw" &
    local rec_pid=$!
    sleep "$DWELL"

    # 3. Stop, then wait for the file to be finalised and stop growing.
    kill -INT "$rec_pid" 2>/dev/null || true
    wait "$rec_pid" 2>/dev/null || true
    local last=-1 now=0 tries=0
    while [ "$tries" -lt 30 ]; do
        now=$(stat -f%z "$raw" 2>/dev/null || echo 0)
        [ "$now" -gt 0 ] && [ "$now" = "$last" ] && break
        last="$now"; tries=$((tries + 1)); sleep 0.5
    done

    # 4. Trim to exactly DWELL seconds of usable footage.
    if [ -s "$raw" ]; then
        ffmpeg -y -loglevel error -i "$raw" -t "$DWELL" -c copy "$clip" 2>/dev/null \
            || ffmpeg -y -loglevel error -i "$raw" -t "$DWELL" -c:v libx264 -crf 20 "$clip"
        rm -f "$raw"
    else
        echo "    ! no footage captured for $route"
    fi
}

echo ""
echo "==> Recording scenes (dwell ${DWELL}s each)"
i=1
for scene in $SCENES; do
    record_scene "$i" "$scene"
    i=$((i + 1))
done

cap_teardown "$UDID" "$BUNDLE_ID"

echo ""
echo "==> Stitching rough cut"
CONCAT="$OUT_DIR/concat.txt"
: > "$CONCAT"
for f in "$CLIP_DIR"/*.mov; do
    [ -s "$f" ] || { echo "  ! skipping empty clip $(basename "$f")"; continue; }
    echo "file '$f'" >> "$CONCAT"
done

DRAFT="$OUT_DIR/revela-walkthrough-draft.mp4"
ffmpeg -y -loglevel error -f concat -safe 0 -i "$CONCAT" \
    -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -an "$DRAFT"

# Sanity check. The failure mode this catches is a clip that recorded the
# springboard or a black screen because the app had not come up yet — it looks
# like a successful run otherwise, and you only notice when you watch it.
echo ""
echo "==> Checking clips actually show the app"
CHECK_TMP="$(mktemp -d)"
for f in "$CLIP_DIR"/*.mov; do
    png="$CHECK_TMP/$(basename "$f" .mov).png"
    ffmpeg -y -loglevel error -ss 3 -i "$f" -frames:v 1 -vf scale=160:-1 "$png" 2>/dev/null || true
    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f" 2>/dev/null)
    python3 - "$png" "$(basename "$f")" "$dur" <<'PY'
import sys, os
name, dur = sys.argv[2], sys.argv[3] or "?"
try:
    from PIL import Image, ImageStat
    if not os.path.exists(sys.argv[1]):
        print(f"    {name:<22} {dur:>7}s  no frame extracted   <- CHECK")
        raise SystemExit
    st = ImageStat.Stat(Image.open(sys.argv[1]).convert('L'))
    mean, sd = st.mean[0], st.stddev[0]
    # A springboard grab or a black screen is either bright-and-busy or flat.
    # Flat (low stddev) is the real tell for "the app wasn't up yet".
    flag = "   <- flat frame, CHECK" if sd < 8 else ""
    print(f"    {name:<22} {dur:>7}s  luma={mean:6.1f} sd={sd:5.1f}{flag}")
except ImportError:
    print(f"    {name:<22} {dur:>7}s  (install Pillow for the frame check)")
PY
done
rm -rf "$CHECK_TMP"

echo ""
echo "==> Done."
echo "    Clips:  $CLIP_DIR"
echo "    Draft:  $DRAFT"
echo ""
echo "    This is a SILENT ROUGH CUT for review — not a finished video and not"
echo "    an App Store preview. Re-time the scenes, then narrate or caption it"
echo "    per docs/WALKTHROUGH.md before sharing it anywhere."
