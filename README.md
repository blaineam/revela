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
  Documents, reveal-day notifications). Also `Ledger` — the app's only *lifetime*
  record (`Documents/ledger.json`), monotonic by construction, and `Achievements`,
  whose rules are built from a requirement vocabulary that must hand back the ledger
  satisfying it. That is what makes `test_everyAchievementIsAttainable` possible.
- `Revela/Sources/Capture` — AVFoundation capture at max sensor dimensions, quality-first.
- `Revela/Sources/UI` — SwiftUI: viewfinder, the Fridge, the Shelf, reveal day.

## Building
```sh
xcodegen                # project.pbxproj is generated, not committed
xcodebuild -project Revela.xcodeproj -scheme Revela \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/revela-dd build
```

Tests (RevelaTests: the ledger, roll store persistence and lifecycle, the
develop pipeline and its crash repair, the Photos archive identity, film cubes and
renders, motion reels, the darkroom inbox) run through Soren — `ios`, `ipad` and
the `l10n` string-catalog lint (see `soren.config.mjs`):
```sh
node ../_shared/soren/soren.mjs run Revela            # every suite
node ../_shared/soren/soren.mjs run Revela ios l10n   # the quick pair
```
or directly:
```sh
xcodebuild test -project Revela.xcodeproj -scheme Revela \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/revela-build
```
Tests never touch the real shelf: `RollStore(directory:ledger:defaults:)` takes a
temp folder, a private defaults suite and an in-memory `Ledger`.

UI tests (RevelaUITests, scheme `RevelaUI`; Soren `ui` on iPhone and `ui-ipad` on
iPad) drive every screen with XCUITest: the studio and shelf, the fridge and the
back of each box, the load ritual, the camera (shutter, wind lever, flash, rewind,
motion reels), the mail-off, the envelope reveal, the photo stack, projector night,
picking up a print, the calendar, the owner's manual and the ledger, and the lab
(develop, agitate, scan, deliver; the share inbox and revela://lab). They launch a
DEBUG build with `-UITestMode` (`Revela/Sources/Library/UITestMode.swift`): a
throwaway shelf and in-memory ledger wiped on every launch, named fixtures
(`-UITestFixture empty|demo|loaded|casual|reel|ready`), no Photos, notifications,
sounds or rating prompts, a stub camera that "captures" a bundled print, and
choreography sped up. Release builds compile none of it.
```sh
node ../_shared/soren/soren.mjs run Revela ui ui-ipad
```

GitHub runs lint, build, unit, qa and e2e on its Macs (`.github/pipeline.json`). The same stages by hand on a Mac:
`node ../_shared/ci/pipeline/pipeline.mjs run [stage] [--full | --skip-tests]`.

## The studio
Rolls come home to a place, not a list: a humming mint fridge of film boxes, shelves of
photo boxes down a corridor, a wall calendar with reveal days circled in pen, a radio,
plants that grow the more you shoot, and eventually a dog underfoot. Keep developing
rolls and a red glow appears at the end of the hall — **The Lab**, a safelight darkroom
where you develop photos from your own library into any stock, trays and agitation and
all. Movie reels shoot at 24 (or Super-8-style 18) fps with optional vinyl-character
sound, and finished rolls project to the TV over AirPlay as a true second screen.
Projector night isn't limited to Revela's own rolls — load photos or videos from your
library straight into the carousel and they go out to the TV alongside the roll.

A book is kept in the darkroom: **the ledger**, reached from section 7 of the owner's
manual. It is the one thing in Revela that remembers — rolls developed, frames printed,
stocks tried, trays agitated — and unlike every other number in the app it doesn't drop
when you throw a box away. Sixteen entries get filed in it over a long acquaintance.
There is no Game Center behind it, no account, and no network call: the ledger is a
file in this app's own container and nothing reads it but this app.

## Website & release
- Homepage: https://wemiller.com/apps/revela/ (source: blaineam.github.io repo, `apps/revela/`)
- App Store: https://apps.apple.com/us/app/revela-vintage-film-camera/id6791874917
  (bundle id `com.blaineam.revela`), listing copy in
  `appstore-metadata.md` (synced with `rocket meta Revela`), ships via
  `rocket build Revela`.

## Roadmap
Per-stock calibration against reference scans, share formats (negative strip, contact
sheet, roll postcard), more studio life, more easter eggs.

$7.99 once. No subscription. You bought a camera; it's yours.

## License

Revela is free software under the [GNU AGPL, version 3 or later](LICENSE). Copyright (C) Blaine Miller.
The name, icon and artwork are not part of that license: see [TRADEMARKS.md](TRADEMARKS.md).
Third-party parts keep their own licenses: see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
Outside contributions need the [contributor agreement](CLA.md).
