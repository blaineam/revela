# Revela 🎞️

**Shoot now. Reveal later.**

A film camera for the phone you already carry. Seven decades of film stock rendered with
the fidelity of a real emulsion and a premium lab scan — and, if you opt in, the honest
ritual of finishing your roll before you see a single frame.

*Revelar* — the Spanish/Portuguese verb for developing film. It also means *to reveal.*

## The covenant (Honest Mode)
- No preview. The finder shows the scene, never the stock.
- No peeking, no switching. One roll at a time; finish it.
- Rewind early and the unshot frames are surrendered.
- Developing takes real time: Rush (1 h), Overnight, or Send-away (3 days).
- Never ruined. Film's heart without film's heartbreak.

## Architecture
- `Revela/Sources/Pipeline` — the lab. Per-stock characteristic curves baked into 64³
  color cubes (`CubeBuilder`), then halation, structured grain, and era optics
  (`FilmRenderer`). Captures are stored latent (as they came off the sensor) and only
  developed when the roll comes back.
- `Revela/Sources/Models` — rolls, stocks, and `RollStore` (JSON index + frame files in
  Documents, reveal-day notifications).
- `Revela/Sources/Capture` — AVFoundation capture at max sensor dimensions, quality-first.
- `Revela/Sources/UI` — SwiftUI: viewfinder, the Fridge, the Shelf, reveal day.

## Building
```sh
xcodegen                # project.pbxproj is generated, not committed
xcodebuild -project Revela.xcodeproj -scheme Revela \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/revela-dd build
```

## Roadmap
Design brief lives in the repo issues / session artifacts: sound design pass, per-stock
calibration against reference scans, video stocks (18/24 fps, gate weave), Lab Mode
(earn it after five rolls), Projector Night over AirPlay, share formats (bordered print,
negative strip, contact sheet, roll postcard), site at blaineam.github.io/apps/revela.

$7.99 once. No subscription. You bought a camera; it's yours.
