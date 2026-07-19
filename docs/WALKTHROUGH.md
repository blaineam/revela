# Revela — walkthrough video

A shareable ~2:10 walkthrough of what Revela actually is. This document is the
script and the capture procedure; `Tools/record_walkthrough.sh` is the automated
half.

Everything below is grounded in the shipping source — routes, durations,
thresholds, and gestures were read out of the code, not from the marketing copy.
Where the marketing and the code disagree, the script follows the code and the
disagreement is called out in [Accuracy notes](#accuracy-notes).

**Status:** the script is final-draft. The capture harness produces a *silent
rough cut* only. Narration, music, and titles are still a manual pass — see
[What is not automated](#what-is-not-automated).

---

## What you can and cannot automate

| Piece | Automated? | How |
|---|---|---|
| Booting a clean sim, PII-free demo state | Yes | `Tools/record_walkthrough.sh` (seeds `RVDemo`) |
| Driving each scene | Yes | `-RVRoute <scene>` deep links |
| Recording each scene to a clip | Yes | `simctl io … recordVideo` |
| Stitching clips into one file | Yes | `ffmpeg concat` |
| **Live gestures inside a scene** (winding the lever, pulling the seal, agitating the tray) | **No** | The routes deep-link to a *state*; they don't perform gestures. Film these by hand. |
| Voiceover, music, titles, colour grade | **No** | Manual |
| App Store preview | **No** | Different requirements — see below |

The honest summary: the harness gets you a correct, repeatable, non-PII
**b-roll reel of every screen**. It does not get you a finished video, and it
cannot, because the most persuasive moments in Revela are physical gestures a
deep link can't perform.

---

## The script

Target length **2:10**. Tone: unhurried, dry, a little wry — the app's own
voice. Never oversell the rendering; the stocks are self-described as
"first-pass tunings."

Timings assume a hand-driven capture. The automated rough cut will not match
these — it holds each scene statically for `DWELL` seconds.

---

### Scene 1 — Cold open · the studio (0:00 – 0:12)

**Route:** `studio` · **On screen:** the kitchen, fridge closed, dog crossing the
floorboards, wall clock ticking, plants either side.

**Action:** Hold still for three seconds. Let the dog walk. Then a slow tap on
the fridge door — it swings to −104°, twelve boxes on four shelves.

> **VO:** "This is a film camera that lives on your phone. Not a filter — a
> whole ritual. It starts, like film always did, in the fridge."

**Caption:** `REVELA — shoot film. wait for it.`

---

### Scene 2 — The fridge · picking a stock (0:12 – 0:28)

**Route:** `fridge` · **On screen:** door open, `FilmBoxView` grid, 3 per shelf.

**Action:** Pan across the shelves. Tap **Sungold 200** → `StockDetailView`
opens: the back of the box, swatch, year, ISO, the blurb.

> **VO:** "Twelve stocks, seven decades. A 1954 slide film. A 1986 drugstore
> colour negative. Two motion picture stocks. Each one is its own colour
> science — curves, grain, halation — not a preset over the top of a photo."

**Caption:** `12 stocks · 1954 → today`

**Do not say:** "identical to real film" or "premium lab-accurate." Say "built
from per-film characteristic curves," which is what the code does.

---

### Scene 3 — The covenant (0:28 – 0:46)

**Route:** `fridge`, then hand-drive `StockDetailView`.

**Action:** On the stock detail sheet, land on the **Honest roll** toggle and
hold. Show the subtitle: *"No preview. No switching. The lab takes its time."*
Then flip through the **Service** picker so all three read on camera.

> **VO:** "Here's the part that makes it Revela. Turn on an honest roll, and you
> give something up. No preview. You wind between every frame. And when you
> mail it off, the lab actually takes its time — an hour if you rush it, twelve
> hours overnight, or three real days if you send it away."

**Caption:** `Rush · 1 hour   Overnight · 12 hours   Send-away · 3 days`

Then the load ritual: tear the foil, canister in, thread the leader, door shut.

> **VO:** "Then you load it, and the app hands you a camera."

---

### Scene 4 — Behind the finder (0:46 – 1:04)

**Route:** `camera` (seeds a `drugstore400` roll, 7 of 24 shot).

**Action:** Show the top plate — rewind crank, the **HONEST ROLL** lamp, the
frame counter reading `07 of 24`. Tap the shutter: the six-blade iris closes.
Then **drag the wind lever** right through its six ratchet detents until it
cocks. Fire again.

> **VO:** "A viewfinder, a wind lever, a frame counter. What you see is the
> scene — never the stock. You won't know what any of this looks like until the
> roll comes back. Every frame costs you something, which is the point."

**Caption:** `no preview · wind between frames`

**Note:** the finder on the simulator is a bundled still (`FinderDemo`). If you
want a live finder, film this scene on a device.

---

### Scene 5 — Mailing it off (1:04 – 1:18)

**Route:** hand-driven from Scene 4 — pull the rewind crank.

**Action:** Trigger the rewind. On an honest roll a confirmation appears:
*"Rewind early? — \<n\> unshot frames go to the lab unexposed. There's no undo —
that's the covenant."* Let that sit for two full seconds. Confirm. Then the
`DropOffView` desk ritual plays: rewinding, back opens, canister out, into the
mailer, flap closes, stamped, sent.

> **VO:** "Rewind before the end and the unshot frames are surrendered —
> they go to the lab unexposed. Then it's out of your hands."

**Caption:** `rewind early = frames surrendered`

---

### Scene 6 — The wait (1:18 – 1:30)

**Route:** `shelf` · **On screen:** the corridor of photo boxes, a desk
calendar for the long waits, an hourglass for anything under two and a half
hours, a sealed envelope, a radio.

**Action:** Pan the shelf. **Tap the hourglass** — the comic-burst callout pops
with the time remaining. Tap the calendar pad to open the month view with the
reveal days circled.

> **VO:** "While it develops, it sits on a shelf. There's a calendar with your
> reveal days circled, and an hourglass when you're close. You get a
> notification when it's ready. There is no skip button."

**Caption:** `no skip button`

---

### Scene 7 — Reveal day (1:30 – 1:50)

**Route:** `envelope` · the sealed `chrome64` roll.

**Action:** This is the money shot — film it slowly. The envelope, addressed to
*The Photographer, 36 Exposure Lane, Grainfield, EK 1935*. **Tap** to flip it
over. Then **drag up** on the flap — the seal fights back, haptics ramping —
past 0.75 and it breaks. The prints slide up. Tap to take them.

> **VO:** "And then, days later, an envelope with your name on it. This is the
> moment the whole app is built around."

**Caption:** `reveal day`

Hold on the opened prints for a beat with no VO.

---

### Scene 8 — The prints (1:50 – 2:00)

**Route:** `stack`

**Action:** Flick the top print away — it tucks under the stack. Pinch into
one to show real resolution. Show a movie frame scrubbing on the reel.

> **VO:** "Full-resolution scans, straight into your photo library. Movie reels
> too — twenty-four frames a second, or eighteen if you load the Super 8."

**Caption:** `full-resolution · into Photos`

---

### Scene 9 — The Lab and projector night (2:00 – 2:10)

**Routes:** `lab`, then `theater`.

**Action:** Two quick beats. The Lab: the red safelight, negatives on the
bench, a hand circling over the developer tray as prints fade in on the wire.
Then the theater: the projector clatters awake, the beam, the couch.

> **VO:** "Develop three rolls and a darkroom opens at the end of the hall,
> where you can put your own photos through any stock by hand. And when you
> want an audience, the finished roll goes to the TV — along with anything else
> you care to load in from your library."

**Caption:** `The Lab — earned after 3 rolls`

**Close:** cut to black, then the title.

> **VO:** "Revela. Seven dollars ninety-nine, once. No subscription, no
> account. Nothing leaves your phone."

**End card:** `REVELA` / `$7.99 once · no subscription · no account` / App Store badge

---

## Accuracy notes

Traps to avoid — each of these is a place the obvious line would be wrong:

1. **"No switching stocks mid-roll" is not an Honest Mode rule.** It's enforced
   for *every* roll that has exposures on it (`RollStore.loadRoll` guards on
   `existing.frames.isEmpty`). An unshot roll swaps freely. The script above
   attributes it to the covenant only in the general sense; don't state it as
   an honest-only restriction.
2. **"Overnight" is 12 hours**, not "a night" in any variable sense. Rush is
   exactly 1 h, send-away exactly 3 days.
3. **The Lab unlocks at three *currently developed* rolls**, not three lifetime
   rolls — though once unlocked it's permanent (`labUnlockedOnce`).
4. **18 fps applies only to Motion 8 '65.** Every other stock records scenes at
   24 fps. Non-reel scenes are capped at 30 seconds.
5. **AirPlay is a true second screen, not mirroring** — but iOS gives no API to
   *start* mirroring, so the app shows a help card. Don't imply one-tap casting.
6. **Don't oversell the emulation.** `FilmStock.swift` describes its own values
   as "first-pass tunings; each stock gets a dedicated calibration pass against
   reference scans before release."
7. **There is no in-app statistics screen.** Don't promise counters or totals.

---

## Capture procedure

### Automated rough cut

```sh
cd <Apps>/Revela
./Tools/record_walkthrough.sh
```

Output lands in `build/walkthrough/`:

- `clips/<nn>-<scene>.mov` — one clip per scene
- `revela-walkthrough-draft.mp4` — stitched silent rough cut

Useful knobs:

```sh
DWELL=10 ./Tools/record_walkthrough.sh                # more footage per scene
SETTLE=8 ./Tools/record_walkthrough.sh                # slower machine? wait longer before rolling
SCENES="envelope stack" ./Tools/record_walkthrough.sh # just the good bit
SKIP_BUILD=1 ./Tools/record_walkthrough.sh            # reuse installed build
UDID=<udid> APP_PATH=<path/to/Revela.app> SKIP_BUILD=1 ./Tools/record_walkthrough.sh
```

#### Two simctl behaviours the harness works around

Both of these produced a run that *looked* successful and was actually
unusable, so don't "simplify" them back out:

1. **`simctl launch` returns when the process spawns, not when the first frame
   is on screen.** Recording before launching banks several seconds of
   springboard at the head of every clip. The harness launches first, waits
   `SETTLE` seconds, and only then starts recording.
2. **`simctl io recordVideo` does not stop promptly on SIGINT.** It finalises on
   its own schedule — measured overshoot ranged from 3 to 35 seconds, so clip
   length cannot be controlled by when you signal. The harness records to a temp
   file, waits for the file to stop growing, then trims to exactly `DWELL`
   seconds with `ffmpeg`.

SIGINT is still mandatory to stop it — `SIGTERM`/`SIGKILL` leave the file
without a moov atom and it won't play.

The run ends with a per-clip `YAVG` (mean luma) report and flags anything
near-black. That is the check for "the app hadn't come up yet," which is
otherwise invisible until you sit down to watch the cut.

**Known imprecision:** the trim uses `-c copy`, which can only cut on a
keyframe. On very static scenes (the camera finder, which is a bundled still)
the encoder emits long GOPs and the clip overshoots `DWELL` — 11.7 s instead of
7 s in testing. Harmless for a rough cut; if you need frame-exact clips, drop
`-c copy` and re-encode.

Scene timing is dominated by `simctl`'s recording start/stop latency, not by
`DWELL`. Budget roughly 45–90 s of wall clock per scene, i.e. 6–12 minutes for
the full eight-scene run.

**`SKIP_BUILD=1` also skips `xcodegen generate`.** That matters: `xcodegen`
rewrites `Revela.xcodeproj`, so never run the default path while someone else
is working the tree.

### Code signing — checked, and it does not bite here

The shared capture library builds with `CODE_SIGNING_ALLOWED=NO`. That has
broken captures on other apps in this folder: anything that reads a **keychain
identity fails outright in an unsigned build**, and the failure is total rather
than partial, so it looks like the harness is broken for reasons unrelated to
the harness. `Tools/capture_screenshots.sh` has been bitten by exactly this.

**Revela was checked and is clear** — there are no `Keychain` / `SecItem` /
`kSecClass` references anywhere in `Revela/Sources`, so the unsigned simulator
build exercises every flow in this script faithfully.

If Revela ever gains a keychain-backed feature and you want it on camera, set
`SIGNED=1`, which builds with signing enabled. Re-check this the moment
anything touches the keychain.

### Demo content and PII

`RVDemo` seeds bundled art only (`DemoPrint0`…`DemoPrint5`, `FinderDemo`) —
three rolls, pre-adopted pets, the Lab pre-unlocked. **No user photos, no real
personal data, ever.** This is the same seed the App Store screenshot harness
uses, so the video and the store screenshots agree with each other.

The envelope is addressed to a fictional "The Photographer, 36 Exposure Lane,
Grainfield, EK 1935" — deliberately not a real name or address.

If you re-record by hand on a personal device, you are no longer covered by
`RVDemo`. Use a demo-seeded simulator, or check every frame before sharing.

### Hand-driven capture (for the gesture scenes)

Scenes 3, 4, 5, 7, and the Lab agitation in 9 need real gestures. For those:

1. Boot the sim and seed it the same way the script does:
   ```sh
   xcrun simctl spawn <udid> defaults write com.blaineam.revela RVDemo -bool true
   xcrun simctl status_bar <udid> override --time 9:41 --dataNetwork wifi \
       --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
       --batteryState charged --batteryLevel 100
   ```
2. Start recording: `xcrun simctl io <udid> recordVideo --codec h264 out.mov`
3. Drive the app by hand.
4. Stop with **Ctrl-C** — `simctl` needs `SIGINT` to finalise the file. A
   killed recording produces an unplayable movie.

To film the live finder (Scene 4), use a device instead: **QuickTime Player →
File → New Movie Recording → camera source = the iPhone**. The simulator's
finder is a static bundled image.

---

## What is not automated

Be realistic about the remaining work — roughly an hour:

1. **Re-record the gesture scenes by hand** (3, 4, 5, 7). The rough cut holds
   these statically and they are the whole emotional payload.
2. **Record the voiceover.** The script is timed for an unhurried read.
3. **Titles and captions.** The `Caption:` lines above are the intended lower
   thirds.
4. **Music**, if any. The app's own radio and projector-fan audio are already
   characterful; consider using the app's sound rather than a music bed.
5. **Colour and export.** Deliver 1080×1920 for social, 1920×1080 for a web
   embed.

Nothing here should be published automatically. Review every frame first.

---

## App Store preview — separate job

This walkthrough is **not** an App Store app preview and should not be uploaded
as one. Previews have their own constraints: 15–30 s, captured on-device at an
accepted resolution, no device frames, no hands, no pricing claims, and audio
rules of their own. If you want one, cut it from Scenes 4, 7, and 8 — the
finder, the envelope, and the prints — and re-shoot on a device.
