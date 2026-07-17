# Changelog

## 0.2.1 — unreleased
- Fix film boxes not tappable: the door's tap target sat outside the 3D
  rotation, so an invisible full-size door still covered the open fridge.
  The hit area now swings with the door.
- Fix every frame developing 90° clockwise: CIRAWFilter already applies EXIF
  orientation for ProRAW, so the manual orientation pass double-rotated.
  Orientation is now applied only when the decoded extent proves the decoder
  skipped it (sensor-native dimensions + a 90°-family EXIF tag).
- Fridge door faces now swap exactly at the visual edge-on moment: the flip
  is driven by the animated angle per frame (Animatable), not a timer — no
  more early/late side-flip in either direction.
- Sound palette softened: global lowpass + eased attacks, mellower clicks,
  warmer paper swishes, peaks reduced across the board.
- Camera body model: the interface is portrait-locked like a physical camera
  — rotate the phone and you're composing landscape through the same finder
  window; nothing re-layouts, and captures stay gravity-correct via the
  rotation coordinator. (Replaces the brief, bad adaptive-layout attempt.)
- Fidelity: 48 MP via Apple ProRAW (plain Bayer RAW is API-capped at 12 MP);
  still developed with the neutral render so the film curve stays in charge.
  Priority: ProRAW 48 → Bayer 12 → HEIF. Latent DNGs (~75 MB each) are
  recycled after develop; the developed frame keeps full resolution.
- Recipes v2.5: dialed texture back from v2 (grain ×0.62, bloom ×0.6,
  vignette ×0.85, gentler S-curve) — nostalgia without the costume.
- Fridge door: raised era panel, chrome trim, and a real inner liner with
  door racks of spare canisters; front furniture crossfades at the edge-on
  moment so the magnet no longer ghosts through an open door. Deeper shadow.
- Finder is now 2:3 portrait when held upright, 3:2 in landscape.
- RAW captures now respect EXIF orientation at develop (CIRAWFilter ignores
  it; read from the DNG container).
- Prints are physical about orientation: portrait shots lie sideways in the
  stack, turn upright when they reach the top, and lie back down when tucked
  away. Flick gesture axes stay screen-aligned while rotated.

## 0.2.0 — unreleased · "the experience pass"
- The Kitchen replaces utility sheets: an interactive fridge whose door swings
  open (seal-pop sound, interior lamp) revealing film boxes on glass shelves;
  swipe up to the shelf above, where developed rolls sit as labeled photo
  boxes and lab rolls as stamped envelopes.
- Photo boxes open onto a felt tabletop: a physical stack of bordered prints
  with penciled captions — flick the top print and it slides off and tucks
  under the stack; tap to hold it close with pinch-zoom and pan.
- Sound design v1: fully procedural mechanical palette (scripts/make_sounds.py)
  — shutter thwack, sprocket ticks, lever throw, foil-and-canister load,
  rewind whir, fridge seal, print slides, box lids — wired to every ritual
  moment alongside haptics. Ambient audio session; respects the mute switch.
- Camera body reskin: brushed-metal top plate with rewind crank, engraved
  wordmark, honest-roll lamp, mechanical frame-counter window; pebbled
  leatherette skin; inset bevelled finder with vignette and bright-lines.
- Launches straight to the camera when film is loaded; the kitchen otherwise.
- Audio session setup moved off the main thread (faster first frame).

## 0.1.1 — unreleased
- Fix crash on shutter with RAW: Bayer RAW capture only supports .speed
  quality prioritization; .balanced made AVCapturePhotoSettings throw.
- Fix TCC privacy-violation kill (the original "crash on back"): album
  creation reads the photo library, which needs NSPhotoLibraryUsageDescription
  and readWrite auth — add-only access made the OS abort the process. With
  limited access, frames now save without an album instead of crashing.
- Capture: Bayer RAW (DNG) latents when hardware supports it; developed with a
  neutral CIRAWFilter render (boost 0, sharpening 0) so the film curve does the
  tone mapping — no more Apple ISP look. HEIF fallback kept.
- Recipes v2: much stronger characteristic curves, decisive split-tone
  crossovers, present grain, halation on all color stocks, new highlight-bloom
  optics stage.
- Camera UX: fixed the advance lever (previous SF Symbol didn't exist —
  winding was impossible after the first shot). Casual rolls now auto-wind;
  honest rolls get a drag-to-wind lever with sprocket detents.
- Rotation: landscape support via AVCaptureDevice.RotationCoordinator —
  horizon-true preview and captures in any orientation.
- Stability: all gallery/detail views decode via ImageIO downsampling instead
  of inflating 48 MP frames (fixes jetsam crash when navigating back); share
  sheet now shares the full-res file URL.

## 0.1.0 — unreleased
- Project scaffold (XcodeGen, iOS 18+, SwiftUI).
- Film pipeline v1: characteristic-curve color cubes, halation, grain, vignette.
- Launch catalog: 12 stocks across seven decades (first-pass tunings).
- Capture at max sensor dimensions; latent storage; develop-on-reveal.
- Honest rolls: no preview, no switching, early-rewind surrender, lab wait
  (Rush/Overnight/Send-away) with reveal-day notification.
- Casual rolls: instant develop.
- The Fridge (load a roll), the Shelf (rolls at the lab / developed), reveal
  grid, full-frame view with share.
- Developed rolls delivered to Photos, one album per roll.
- App icon: "The Reveal" (generated by scripts/make_icon.swift).
