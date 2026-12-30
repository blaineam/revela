# Game Center achievements in Revela — design note

**Status: DECIDED AND BUILT — the local route.** GameKit was declined. The
recommendation in [§5](#5-the-recommendation) was accepted verbatim ("if we can
do a local Achievements without Game Center that works for me so we maintain
user privacy") and shipped on `revela-next`, targeting the release *after*
1.0.0 build 18 (submitted 2026‑07‑17).

What exists now, and where:

| Piece | File |
|---|---|
| The lifetime statistics store — `Documents/ledger.json`, monotonic by construction | `Revela/Sources/Models/Ledger.swift` |
| The sixteen entries, as `Requirement`s that must supply their own witness | `Revela/Sources/Models/Achievements.swift` |
| The ledger page and the "FILED" card | `Revela/Sources/UI/LedgerView.swift` |
| Attainability + monotonicity + migration tests | `RevelaTests/LedgerTests.swift` |

All sixteen proposed achievements shipped, unchanged in intent. Sections 1, 2
and 4 below are kept as the record of *why* GameKit was declined; section 3 is
the finding that turned out to be the whole job. No `GameKit` import exists in
the project and none should be added without revisiting §2.

**Recommendation up front: don't ship GameKit. Ship the same idea locally.**
The rules permit it; the reasons not to are brand and cost, not policy. The
argument is in [The recommendation](#the-recommendation). The achievement set is
designed to be valuable either way, because both routes need the same missing
piece: Revela currently keeps no lifetime statistics at all.

---

## 1. Can a non‑game do this?

Short answer: **yes, this is permitted.** There is no category gate anywhere in
Apple's rules. Checked against current documentation rather than recollection:

### Nothing in the guidelines restricts it

Game Center appears exactly three times in the
[App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/),
and all three are anti‑abuse clauses, not eligibility ones:

- **4.5.3** — "Do not use Apple Services to spam, phish, or send unsolicited
  messages to customers, including Game Center…" plus a prohibition on mining
  Player IDs.
- **4.5.5** — "Only use Game Center Player IDs in a manner approved by the Game
  Center terms and do not display them in the app or to any third party."
- **2.5.3** — malware clause; mentions Game Center only as a vector.

There is **no** guideline covering achievements, leaderboards, gamification, or
"apps mimicking game mechanics." Guideline 4 (Design) has no gamification rule.

### Nothing in App Store Connect gates on category

[Overview of Game Center](https://developer.apple.com/help/app-store-connect/configure-game-center/overview-of-game-center)
and
[Manage an app version for Game Center](https://developer.apple.com/help/app-store-connect/configure-game-center/manage-an-app-version-for-game-center/)
state the requirements as: the **Game Center entitlement**
(`com.apple.developer.game-center`) in the entitlements plist, plus Game Center
features configured in App Store Connect before submission. Note the second page
says "**Apps** offering Game Center features," not "Games." The only stated
eligibility gate is distribution status, not category.

The entitlement requirement has been mandatory since 2023‑08‑16
([upcoming requirements](https://developer.apple.com/news/upcoming-requirements/?id=06262023a)).

### The documentation is game‑flavoured but not prohibitive

[GameKit](https://developer.apple.com/documentation/gamekit) and
[GKAchievement](https://developer.apple.com/documentation/gamekit/gkachievement)
say "your game" throughout — "An achievement you can award a player as they make
progress toward and reach a goal in your game." That is Apple writing for its
expected audience. It is never converted into a rule, and there is no "games
only" clause anywhere.

### Precedent

Apple News+ puzzles use Game Center leaderboards while News is categorised under
News, not Games. First‑party, so not binding — but it demonstrates Apple does not
treat Game Center as category‑locked.

### The real review risk

Not "you're not a game." The documented rejection pattern is the inverse:

> "We found that Game Center has been enabled for your app but there are no
> Game Center features within the app."

Combined with **2.3.1(a)** — "Don't include any hidden, dormant, or undocumented
features… All new features… must be described with specificity in the Notes for
Review section (generic descriptions will be rejected) and accessible for
review."

So if we shipped it, the requirements would be: a **visible** achievements entry
point in main navigation (not buried in settings), and specific review notes
naming the screen and how achievements unlock. Revela's review notes already
walk reviewers through an 8‑step path; achievements would need adding to it.

### Caveats found in the process

- **Per‑version, and effectively one‑way.** Game Center is enabled on a version.
  Once a version ships with it approved, it cannot be disabled *for that
  version* — you disable it on a subsequent submission. Turning back is a
  release cycle, not a toggle.
- **Given this repo's xcodegen history, verify the entitlement lands in the
  built binary**, not just in `project.yml`. Entitlements have silently gone
  missing here before.
- **No discovery upside.** The
  [Apple Games app](https://developer.apple.com/games-app/) page is precise:
  "*Games* that are available on the App Store will automatically appear on the
  Games app" and "*games* that include Game Center features and In‑App Events
  are prominently displayed." Both sentences say games. A Photo & Video app
  almost certainly will not surface there. We would take on the entitlement, the
  sign‑in interstitial, and the decline‑path handling for in‑app mechanics only.

---

## 2. Privacy — this is the part that actually matters

### The label technically doesn't change

Per [App privacy details](https://developer.apple.com/app-store/app-privacy-details/):

> "If you collect data about your app from Apple frameworks or services, you
> should indicate what data you collect and how you use it. **You are not
> responsible for disclosing data collected by Apple.**"

So Game Center data is Apple‑collected, not developer‑collected, and the nutrition
label would not need new entries — **provided** we never pull `GKLocalPlayer`
data (player ID, alias, avatar) into our own storage or analytics. Revela has no
backend, so that's easy to honour. If we ever persisted a player ID it would
become our collection, declarable under Identifiers.

### What Apple collects

Per [Game Center & Privacy](https://www.apple.com/legal/privacy/data/en/game-center/):
nickname, avatar, scores and other activity information; a list of Game Center
friends, who you play with and when; and interaction data. Associated with the
user's Apple Account and retained as long as that account exists.

### The brand problem

This is the real issue, and it is not a legal one.

Revela's entire positioning is that nothing leaves the device. The App Store
description, the website, and the in‑app copy all say some version of:

> "Your photographs never leave your devices. No account, no server, no tracking
> — just you, a fridge full of film, and the mail."

Game Center is an **Apple Account‑backed social service**. Enabling it means:

- The user needs an Apple Account signed into Game Center.
- Achievement unlocks are transmitted to Apple and associated with that account.
- A sign‑in interstitial view controller appears, which we must present.

None of that touches photographs — the claim about *photographs* stays literally
true. But "no account" would stop being true, and a careful reader would be
right to call it a walk‑back. At minimum we would need to soften the marketing
claim to something like "your photographs never leave your device" and add a
disclosure wherever achievements are surfaced:

> Achievements use Apple's Game Center. Your unlocks are shared with your Apple
> Account. Your photographs are not — they never leave your device.

That is a real cost to the cleanest sentence in the product's marketing, paid in
exchange for badges.

### Declining must be free

Per [Authenticating a player](https://developer.apple.com/documentation/gamekit/authenticating-a-player),
if the player declines, `isAuthenticated` is `false` and Apple's own instruction
is: "In this case, **disable Game Center in your game**." We would also need to
handle `isUnderage`, `isMultiplayerGamingRestricted`, and
`isPersonalizedCommunicationRestricted`.

**Hard architectural constraint:** achievements must be a strictly additive
layer. No camera, roll, lab, shelf, or projector functionality may depend on
authentication succeeding, and authentication must never be triggered at launch —
only on first achievement‑relevant action, or from the achievements screen.

---

## 3. The blocker nobody has costed: Revela keeps no statistics

This is the finding that should drive the decision.

**There is no statistics system in Revela. None.** No `Stats` type, no counters
file, no aggregate `UserDefaults` keys.

What is persisted today:

- `Documents/rolls.json` — `[Roll]` with `id, stockID, capacity, honest,
  audioMode, service, loadedAt, status, frames, reelSeconds, opened, receivedAt`
- `UserDefaults`: `labUnlockedOnce`, `autoReloadEnabled`, `lastLoad.*`,
  `photos.save`, `radio.isOn`, `pets.dogsEnabled`, `pets.catsEnabled`,
  `pets.ownedDogs`, `pets.ownedCats`
- EXIF/QuickTime identity stamped into delivered prints (`PhotoArchive.FrameIdentity`)

Every "progress" number in the app is **derived live from `store.rolls` at render
time**, and every one is a *current‑inventory* count, not a lifetime count.
Delete a box and it decrements. `developedRolls` drives plant growth; the pets
roster (`pets.ownedDogs` / `pets.ownedCats`) is the **only monotonic,
non‑decreasing record of progress in the entire app.**

Things that do **not** exist and would need building: lifetime rolls shot,
lifetime frames, rolls by stock, lab develop count, cumulative days waited,
streaks, whether a roll was rewound early (`rewindEarly()` sets no flag),
projector nights, honest‑vs‑casual ratio, first‑launch date.

**So the work is not "wire up GameKit." It is "build a lifetime statistics
store, then wire up GameKit."** The first part is most of the effort and all of
the risk — it touches `RollStore`, needs migration for existing users (whose
history is unrecoverable, so everyone starts at zero), and must survive box
deletion, which today's derived counters explicitly do not.

---

## 4. Proposed achievement set

Sixteen, in Revela's voice. Restraint and patience are the virtues rewarded;
nothing rewards volume for its own sake, and nothing can be farmed by shooting
casual rolls quickly.

**Trackability key:** ✅ derivable from state that already persists · ⚠️ needs new
lifetime instrumentation

| # | Title | Description (player‑facing) | Trigger | Track |
|---|---|---|---|---|
| 1 | **First Light** | Your first roll came back. | A roll transitions to `.developed` for the first time. | ⚠️ needs a one‑shot flag; the event exists in `developIfReady()` |
| 2 | **The Covenant** | You shot an honest roll to the last frame. No rewinding. | Honest roll reaches `frames.count == capacity` and is dropped off full. | ⚠️ `rewindEarly()` records nothing today |
| 3 | **Patience, Developed** | You sent a roll away and waited three real days. | A `.sendAway` honest roll completes develop. | ⚠️ needs completion record keyed by service |
| 4 | **No Peeking** | Ten honest rolls, finished. | 10th honest roll developed. | ⚠️ lifetime counter |
| 5 | **Twelve Boxes** | You've shot every stock in the fridge. | Union of `stockID` over developed rolls covers all 12. | ⚠️ persisted stock set (must survive deletion) |
| 6 | **Cold Storage** | A roll sat loaded in the camera for thirty days before you finished it. | On drop‑off, `now - loadedAt >= 30d`. | ✅ `loadedAt` already persisted |
| 7 | **The Long Hall** | The darkroom opened at the end of the corridor. | `labUnlockedOnce` becomes true (10 developed rolls, or a purchase). | ✅ already persisted |
| 8 | **Safelight** | You developed your own photographs by hand. | First `addLabRoll` completion. | ⚠️ lifetime counter |
| 9 | **Agitator** | You agitated a tray to a full, honest hundred percent. | Lab develop reaches `revealProgress >= 1.0` by drag, not timeout. | ⚠️ new |
| 10 | **Twenty‑Four a Second** | You shot a motion reel and developed it. | A roll with `reelSeconds != nil` reaches `.developed`. | ⚠️ lifetime flag |
| 11 | **Super 8** | You loaded Motion 8 '65 and shot it at eighteen frames a second. | Developed reel roll with `stockID == "motion8"`. | ⚠️ lifetime flag |
| 12 | **Projectionist** | You ran a projector night from the first slide to the last. | `ProjectorView` advances through every frame of a box. | ⚠️ new |
| 13 | **Second Screen** | A finished roll played to a television. | `ExternalSceneDelegate` hosts a projection session. | ⚠️ new |
| 14 | **Contact Sheet** | A hundred frames developed. | Lifetime developed frames ≥ 100. | ⚠️ lifetime counter (progress achievement) |
| 15 | **The Archive** | Five hundred frames developed. | Lifetime developed frames ≥ 500. | ⚠️ lifetime counter (progress achievement) |
| 16 | **Good Dog** | Someone moved in. | First entry appears in `pets.ownedDogs`. | ✅ already persisted and monotonic |

Two only are free today (6, 7), plus 16 which rides the pets roster, and 1 is
nearly free. **Twelve of sixteen require new persistence.**

### Deliberately excluded

- **Anything competitive.** No leaderboards. "Most rolls shot" is exactly the
  metric Revela is arguing against, and a leaderboard would turn restraint into
  a losing strategy.
- **Anything rewarding speed.** No "develop 5 rolls in a day" — that pushes
  people to casual rolls and rush service, i.e. away from the product's thesis.
- **Anything punishing.** Nothing for rewinding early; surrendering frames is
  already the cost.

### Presentation

If built on GameKit, set `showsCompletionBanner = false` and surface unlocks in
Revela's own idiom — a stamped card on the shelf, a note on the fridge door —
rather than letting a system banner with Game Center's playful visual language
interrupt a shoot. The tonal mismatch between a GameKit banner and the envelope
scene is severe.

---

## 5. The recommendation

**Build the achievement set. Do not build it on GameKit.**

Ship it as a local **darkroom ledger** — a page in the owner's manual, or a
pinned card on the fridge — backed by a new lifetime statistics store.

### Why

1. **The brand cost is real and the benefit is not.** "No account, no server, no
   tracking" is the cleanest sentence in Revela's marketing. Game Center
   requires an Apple Account and transmits unlocks to Apple. We would trade a
   genuine differentiator for badges that, per Apple's own Games‑app wording,
   won't even earn us discovery placement in a Photo & Video category.
2. **The work is the same either way, minus the risky part.** Twelve of sixteen
   achievements need a lifetime stats store that doesn't exist. That store is
   the whole feature. GameKit adds entitlement management, an interstitial,
   decline/underage/restricted handling, per‑version irreversibility, and a new
   review surface on top — for no additional user‑visible capability.
3. **It fits the app better.** Revela already measures progress in plants, pets,
   and shelf space rather than numbers. A hand‑set ledger card is in voice. A
   system achievement banner is not.
4. **It keeps the door open.** The stats layer is the prerequisite for GameKit
   anyway. If Game Center still looks attractive in a year, the expensive half
   is already done and the addition is mechanical.

### The downside of this recommendation, stated plainly

- **No cross‑device sync.** Game Center would carry unlocks between the user's
  iPhone and iPad for free. A local ledger doesn't. Mitigation: the achievement
  state could ride the existing Photos EXIF archive mechanism
  (`PhotoArchive.FrameIdentity`), which already reconstructs the shelf — but
  that is additional design work and it is genuinely less robust than Apple's.
- **No social proof.** No shared achievement surface, no friends comparing.
  For a solitary, deliberately private app this is arguably correct, but it is a
  real thing being given up.
- **We build and maintain the UI ourselves** instead of getting Apple's
  achievements dashboard for free.
- **Everyone starts at zero.** Existing users' history is unrecoverable either
  way — no lifetime data was ever written. Worth an explicit line in the release
  notes so it doesn't read as a bug.

### If the decision goes the other way

Ship GameKit only alongside all of:

- The lifetime stats store first, as its own release, verified over a real
  update cycle before any achievement depends on it.
- A visible achievements entry point in main navigation (guards against the
  documented "Game Center enabled but no features found" rejection).
- Specific review notes naming the screen and unlock conditions — generic notes
  are explicitly rejected under 2.3.1(a).
- Authentication deferred to first achievement‑relevant action, never at launch.
- Full decline / underage / restricted handling, with every feature working
  unauthenticated.
- Marketing copy corrected on the App Store listing, the website, and in‑app —
  "no account" becomes false the day this ships.
- `com.apple.developer.game-center` verified **in the built binary**, not just
  `project.yml`.

---

## Sources

- [GameKit](https://developer.apple.com/documentation/gamekit)
- [GKAchievement](https://developer.apple.com/documentation/gamekit/gkachievement)
- [Authenticating a player](https://developer.apple.com/documentation/gamekit/authenticating-a-player)
- [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (4.5.3, 4.5.5, 2.5.3, 2.3.1(a), 2.3.5)
- [Overview of Game Center — App Store Connect Help](https://developer.apple.com/help/app-store-connect/configure-game-center/overview-of-game-center)
- [Manage an app version for Game Center](https://developer.apple.com/help/app-store-connect/configure-game-center/manage-an-app-version-for-game-center/)
- [Game Center entitlement requirement](https://developer.apple.com/news/upcoming-requirements/?id=06262023a)
- [App privacy details](https://developer.apple.com/app-store/app-privacy-details/)
- [Game Center & Privacy](https://www.apple.com/legal/privacy/data/en/game-center/)
- [Apple Games app](https://developer.apple.com/games-app/)
