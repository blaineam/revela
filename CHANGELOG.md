# Changelog

## 1.2.0 — unreleased

Revela becomes free, with one film stock the person chooses. The other eleven films, the darkroom, the one-hour lab and instant developing are one-time purchases, and "Everything in Revela" is all of it, including what's added later. Miller Suite, Player Won and Ultimate plans include everything. Everyone who bought Revela before keeps everything. The rules are in `docs/PLANS.md`.

New screens: the film counter (from the owner's manual), which is the plans screen all the apps share, with Revela's own pictures; the free film choice, and a page for each film that shows a photo developed on it. Locked boxes in the fridge carry a price, and the hall ends in a dark door until the darkroom opens.

Fixed: on an iPhone held upright the camera's viewfinder is centred again, with its controls below it. The side column is now only for the folded iPhone Duo and wide screens.

The app's privacy manifest now lists every system API it uses, for the app and its extensions.

Purchases: a refunded plan is recognised as refunded, and purchases are checked more strictly and stay valid over time.

The darkroom opens by itself after ten developed rolls (it was three). A darkroom that is already open stays open. Overnight is now the lab a new person starts with.

## 1.1.7 — 2026-12-29

Miller Suite: an optional screen, reached from the owner's manual, sells the Suite (monthly, yearly) and Ultimate (monthly, yearly, lifetime) plans with Restore and Redeem offer code. They unlock paid features in the owner's other apps and support Revela; nothing in Revela is locked. An owned plan is recognised and shared with the other apps.

## 1.1.4 — 2026-12-09

Security hardening, second pass (no user-visible change): the darkroom refuses images that declare absurd pixel dimensions before decoding them, the inbox drain only accepts plain files (never symlinks or directories), fails closed when a size can't be read and stops at a per-batch memory budget, and the projector's staged copies use a sanitised filename extension.

Security hardening (no user-visible change): photos handed over through the share extension, the darkroom inbox or "Open in Revela" are size-capped before loading, and the extension only writes strictly sanitised filename extensions into the shared inbox.

## 1.1.3 — 2026-10-14

Optimized for iPhone Duo: the studio, kitchen and camera fit the screen opened or folded, and the App Store listing now carries iPhone Duo screenshots in all nine languages.

Camera on wide canvases (iPad, Duo opened): the film-wind lever now runs along the bottom of the finder instead of being squeezed into the trailing column, so it is fully reachable.

Camera on the folded iPhone Duo: the stock badge (two lines), status, flash and Studio now hang in the status stack's strip below the cutout, clock and Wi-Fi ring, flush to the trailing edge; the top plate clears the cutout; the shutter and wind lever ride lower; the finder grows into the freed width.

Close/projector/camera buttons on the print stack, ledger, manual, prop showcase and studio no longer sit under the Duo's cutout or status block.

Fridge: film boxes scale to fit the fridge interior (clear of the door hinge and walls, never past the bottom) at every canvas size.

Camera on the folded iPhone Duo: the top plate and the control column now stay clear of the OS status column, the finder is sized to fit fully on screen at film aspect with even margins, and the stock badge, status, flash and studio buttons sit together in one stack at the top of the trailing column.

Kitchen dog: he now stands on the floor in front of the fridge, its door and the plants (never behind them), and waits at the edge of the door's swing while the fridge is open, walking on once it closes.

Kitchen wall decor (calendar, clock, framed photos) now hangs in clear wall space, never behind the fridge or plants: beside the plants on wide canvases, in a band above a slightly shorter fridge on narrow ones.

Camera: on phone-shaped canvases, including the folded iPhone Duo, the flash, studio, status and film-stock indicators move to a slim trailing column so the finder grows; the shutter and wind lever stay at the bottom.

Kitchen: the fridge and both plants now stand on the floor line at every canvas size (phone, iPad, iPhone Duo open and folded) instead of floating on the wall; the wall decor hangs relative to the fridge's real position.

Camera: on wide canvases (iPhone Duo opened, iPad, phone held sideways) the shutter, flash, studio button, status and film-stock badge move to a column on the trailing edge, inside the trailing safe area, with the finder filling the leading side. Portrait phones keep the bottom control bar.

Scenery now bleeds to the glass on iPhone Duo and landscape: the kitchen walls and floors, shelf planks and string lights, the lab's bench and print wire, the theater couch, and the camera's top plate no longer stop short of the trailing safe-area column the OS uses for its clock and Wi-Fi ring. Controls and text stay inside the safe area; portrait layouts are unchanged.

## 1.1.2 — 2026-10-05

Roll data safety: Revela no longer overwrites the rolls file when it can't be read. Unreadable rolls are preserved and carried through subsequent saves instead of being dropped.

Archive Lab: prints are now handled like developed rolls, with a stable identity, delivery to Photos, and restore support.

Print identity: the frame identity is written into HEIC prints at encode time, and identities are backfilled into existing prints.

Restored the share extension, App Group, revela:// URL handling, and iPad multi-window support.

Developed rolls are now counted even when Photos delivery is disabled.

Internal: restored the test target and scheme, added isolated storage seams and unit tests across the roll store, develop pipeline, Photos archive, film, reels, and lab, added iOS, iPad, and localization build gates with signed test builds, and refreshed the store name's source hash after the title rename.

## unreleased · "the studio, closer up"
- Internal: UI tests. A new RevelaUITests target (scheme RevelaUI, Soren `ui`
  and `ui-ipad`) walks every screen on iPhone and iPad — studio, shelf, fridge,
  load ritual, camera, mail-off, envelope, photo stack, projector, print pickup,
  calendar, manual, ledger and the lab — against a DEBUG-only `-UITestMode`
  (isolated throwaway shelf, fixtures, stub camera, no Photos/notifications/
  sounds, fast choreography). Views gained accessibility identifiers; nothing
  visible changed.
- **"Revela" is back in the share sheet.** Share up to 12 photos from Photos
  or any app and they're dropped at the darkroom: Revela opens straight into
  the lab with them on the bench (or collects them the next time you open it).
  The share extension shipped in 1.0.0 and was lost from the project in 1.1.0
  along with its App Group and the revela:// link it uses to open the app; all
  three are restored. Its messages are translated into all eight languages, and
  a shared batch now arrives in the order you picked it.
- iPad windowing is back: Revela resizes freely and joins Split View again
  (1.1.0 had quietly re-locked it to full screen), in any orientation.
- Rolls saved by a newer Revela survive an older one. A roll this version
  can't read is now kept exactly as written and saved back alongside the
  others, so going back a version and forward again loses nothing.
- Prints developed before identities were written at develop time get theirs,
  once, quietly in the background after launch — the file's image data isn't
  touched. Any of those prints that goes to Photos again (after a rotate, say)
  now carries what "Restore boxes from Photos" needs; copies already in your
  Photos library can't be changed by the app and keep what they were saved with.
- **Prints made by hand in the Lab are archived like any developed roll.**
  Each one carries its identity from the moment it's developed (written by
  the develop itself, no second pass), marked as a Lab print, and the roll goes
  to the Revela album in Photos under the same "Save to Photos" setting —
  so "Restore boxes from Photos" now brings Lab rolls back too, as Lab rolls.
  A finished Lab roll also counts as a developed roll for the rating prompt.
  Lab prints already on the shelf get their identity in the same quiet,
  lossless background pass (it runs once more for them); Lab rolls made before
  this update aren't sent to Photos after the fact.
- **A ledger is kept in the darkroom.** Section 7 of the owner's manual opens a
  ruled logbook page: running totals of what you've actually done with this
  camera, and sixteen entries that get stamped FILED as you earn them —
  First Light, The Covenant, Cold Storage, Safelight, Projectionist, The
  Archive, and the rest. Entries you haven't reached are in pencil with their
  standing, so nothing is hidden behind a mystery.
- This is the first thing in Revela that **remembers**. Every other number in
  the app has always counted what's on the shelf right now, so throwing away a
  box quietly undid it. The ledger only ever goes up: it's a separate record
  that a deleted roll cannot reach, and it has no way to be decremented even
  by mistake.
- **No Game Center, no account, no network.** The ledger is a file in Revela's
  own container. Nothing about it is uploaded, and there is no code in the app
  that could — the whole reason it was built this way rather than on Apple's
  achievement service. "No account, no server, no tracking" stays true.
- If you were already using Revela, the ledger opens from the boxes still on
  your shelf and starts everything else at zero. It never guesses at a past it
  wasn't there for — a roll dropped off before this release has no recorded
  carry time, so it counts as none rather than as a number invented from the
  lab's own wait.
- Projector night takes anything: a library button in the projector's controls
  opens the system photo picker, and whatever you choose — photos or videos —
  drops into the carousel beside the roll and goes out to the TV with it. The
  picker runs out of process, so Revela never asks for your library and only
  ever sees the pictures you hand it.
- The dog no longer bolts when you pet him. He used to trot a third of the room
  away from your finger, which read as a startled animal; now he pants, wags
  and bounces where he stands. He still wanders on his own time.
- Tapping The Lab from inside the studio goes to the darkroom, full stop. It
  used to do nothing at all until you tapped CAMERA, which then dumped you into
  the lab by way of the wrong room. Leaving the lab puts you back in the studio
  you came from.
- The CAMERA button moved to the top right of the studio: it was parked on top
  of "The Lab" neon and covering all but its first letter.
- Lab prints hang FROM the wire now — it threads through each clothespin peg
  instead of the prints floating below a disconnected line.
- Fridge magnets sit in the door's lower two-thirds: they no longer creep up
  over the REVELA nameplate when closed, and they ride the door face in every
  state so they stop shifting downward as the door opens (the old two-layer
  handoff is gone — one owner, no jump).
- Tap a waiting hourglass for a comic-burst callout of the time left — "6m",
  "3h", "2d" — so you can see the wait at a glance.
- The hourglass callout no longer wraps its time onto separate lines: the
  burst now sizes itself to the label, so "soon" and "<1m" read as one word
  inside one badge instead of a letter-tall smudge on the shelf.
- Color stocks got their depth back. The zero-boost RAW develop was honest
  but *flat* — the baseline contrast a lab scanner adds was missing, so
  Portrait 400 (and friends) came out milky. Developing now starts from a
  fixed, deterministic "scan" curve (same for every frame — still none of
  Apple's adaptive look) before the stock's own emulsion takes over, and
  Portrait 400's curve was retuned from velvet-flat toward velvet-rich.
- Book knick-knacks are solid — the spine gradient used to be part-transparent
  and let the wall show through.

## 1.0.0 — submitted · "the lab pass"
- The Lab fades up from darkness like eyes adjusting through a door —
  no more sheet-of-paper slide up from the bottom (entering AND leaving).
- Fridge magnets, the note, and the polaroid live in one persistent layer
  now: a fast door-slam spills them and they ARC to the floor with a bounce,
  then FLY home when it's clear — real animated motion, never a teleport,
  and they never flicker or reload their image mid-flight.
- The hourglass sand pools above the waist and takes the glass's own bulb
  shape (it used to be a floating column that broke the illusion).
- The right-hand studio plant sits clear of the fridge (clipping the screen
  edge is fine — plants live at the edges of rooms).
- The Lab answers your hands: tap the safelight to clink and flicker it,
  the chemical bottles rattle in place, hanging prints pendulum from their
  clothespins with the faintest breath of wind, and agitating the developer
  now sloshes like liquid instead of rustling like paper.
- New "Reload my usual roll on launch" in the owner's manual: open straight
  to the finder with a fresh roll of your last-used stock and settings. Until
  the first exposure you can still swap to any other box; after that it's film.
- The foil tear is satisfying now — a soft notch-pop and a rounded,
  paper-crinkle rip in three gentle pulls, no hissy top end.
- The in-app projection screen stays hung through the whole show, exactly
  like the mirrored screen: dusk-gray fabric before the lamp lights, and
  only the picture blinks between slides — the sheet never goes black.
- Long movie reels no longer crash the app: reels record at 1080p instead
  of the photo preset's near-photo-resolution video, every developed frame
  releases its buffers with its iteration, and the developer writes to a
  sidecar it only moves into place on success — a crash mid-develop can
  never bless a half-written movie as "done" (the blank-card bug). Rolls
  already stuck with a blank movie card repair themselves on next launch.
- The share sheet actually carries photos in now (providers refuse to LOAD
  the abstract image type they conform to — we ask for their concrete type,
  with a raw-bytes fallback), and after a successful drop it does its best
  to walk you straight into the darkroom (revela://lab).
- Wall knick-knacks keep below the SWIPE UP hint on every screen shape.
- Pet shadows are pinned to the feet inside the figure's own scale — small
  breeds no longer levitate over a shadow parked at the wrapper floor.
- The foil rip plays when the halves actually part (it used to fire while
  the packet slid out, buried under the box sound) — and it's a real rip
  now: a snap, then three distinct pulls.
- App Store screenshot rig: deterministic, PII-free scenes driven by launch
  routes, bright bundled demo prints, permissions pre-granted, pristine
  container per run.
- Mailing off happens on the desk now, like loading: the roll rewinds (the
  crank runs exactly as long as your frame count deserves, rate-matched),
  the camera back opens, the canister comes OUT, crosses the desk and
  slides down INTO the mailer's open mouth (behind its front panel — no
  phasing), the flap seals, the stamp lands ON the paper, and off it goes.
- The shutter is an iris now: six blades close over the viewfinder and
  reopen — no more full-screen blackout.
- Flash for low-light film: a bolt toggle on the camera body cycles
  off → auto → on.
- Waiting rolls read as TIME: short waits are an hourglass whose sand is
  the actual countdown; long waits are a desk calendar showing the return
  day and hour.
- The darkroom door's opening spills a room's worth of red — the doorway
  behind it glows safelight, not void.
- The owner's manual sits on the cabinet BEHIND the door plane — no more
  collisions; fallen magnets live on the floor independent of the door,
  only climb back when it's closed, and drop again if you open it on them.
- The dog can't teleport anymore: strides are single-flight, posture never
  changes mid-hop or mid-walk.
- The photo stack honors the safe area; rotate lives bottom-right, the bin
  bottom-left, both far from everything else.
- Fridge slimmed a touch so the plants breathe; the door-back racks hold
  their rolls behind a real front lip with pocket shadows; foil tearing
  actually sounds like foil; the mug handle is a bar from above; the pug's
  tail is a proper cinnamon roll; the "crevice" was the door's shadow all
  along — a flush door now casts a flush shadow.
- The projector fan can never outlive the theater: the delayed "clatter
  awake" checks whether you already left before starting the hum.
- The lab door now SWINGS WIDE first, then you step through the doorway
  into the black — the zoom follows the swing instead of replacing it.
- Darkroom bottle labels never wrap ("DEVELOPER" is one word again).
- The lab doorway, done right: a full-size paneled door standing on the
  floor, hinged left with the safelight pouring out of the OPENING on the
  handle side, and the neon "The Lab" script mounted over the doorframe —
  not on the fridge wall (nothing shares wall space with the sign anymore).
- The home theater: choosing the projector now settles you into a room —
  a warm side lamp dims, the little carousel projector clatters awake on
  its stand (lens glow, spinning reel, dusty beam), and the show plays on
  a wall screen over the back of your couch. Reels hand their video to an
  AirPlay screen when one is routed, and the projector page reminds you
  that the big-screen slides ride Screen Mirroring.
- Fallen fridge magnets now fall all the way DOWN: they tumble off the
  door, foreshorten flat onto the floor plane at the fridge's feet, and
  spring back up to fresh spots.
- The photo stack opens over the blurred shelf — you're still in the room,
  the box opens in place, and boxing up puts it back on its shelf. The
  trash control moved to a lonely corner, far from the box-up button.
- Every roll gets the rituals now: casual rolls rewind, drop into the
  mailer, and get stamped just like honest ones (they just come back fast).
- Rolls in the mail sit on the shelf as brown-paper PARCELS (twine and a
  pasted label with the return date). Envelopes only appear when the roll
  actually arrives. No more text floating under shelf objects — names are
  written on the things themselves.
- Rotating a print updates every view of it instantly (stack, pickup,
  magnets, wall frames, envelope peek).
- The envelope's sealed flap lies on TOP of the folded back, and only
  tucks beneath the prints after the opening swing finishes.
- The Photos library is now a real archive: every delivered print carries
  its roll and frame identity inside its own EXIF (movies carry it in
  QuickTime metadata), delivery is optional (owner's manual toggle), and
  "Restore boxes from Photos" rebuilds your shelf on a new phone from the
  Revela album alone.
- The radio no longer haunts you: loops paused by the system only resume
  if they were actually playing, and a switched-off radio stays off.
- Right-side plants stand beside the fridge, not behind it; the extrusion
  corner seam is gone; shoebox lids sit ON their boxes; picking up the
  owner's manual sounds like paper now, not mail.
- Zero-warning policy: warnings are now build errors. Cleared the whole
  board — async poster frames (the deprecated copyCGImage is gone), the
  iOS 18 export API for video rotation, no captured-var actor crossings,
  and the writer plumbing's non-Sendable callbacks are boxed with their
  serial queues doing the synchronizing.
- The owner's manual moved to the handle side of the fridge top, out of
  the door's swing.
- Believable depth, for real this time: a proper cabinet-projection
  extrusion (bright top plane, darker side plane, hard corner edges) under
  the fridge, the film boxes, and the print shoeboxes — no more shell smears.
- Film boxes are PORTRAIT now, proportioned like a real 35mm box: brand
  band, big ISO, film-type line, "135 · 36 EXP" footer. The same box (not a
  stand-in) appears at desk scale in the loading ritual.
- The canister is a canister: crimped lips top and bottom, spool stem,
  wrapped label with cylinder shading — sized honestly against the camera
  back, and the fridge-door racks hold real mini canisters.
- Shelf items finally SIT ON the shelves: rows render over the plank's top
  surface and captions paint onto the shelf edge like little labels.
- Pets: far-side legs and ears are present and opaque (shadow-toned, never
  translucent), sitting tails lie on the ground (the dog's sweeps out
  behind, the cat's wraps around the front paws), the collar tag hangs
  snug off the LOW end of the band, and far ears tuck behind the crown.
- The lab is earned: the darkroom end of the hall (door, neon script, red
  glow) appears only after three rolls have come home — and stays.
- The lab door stands on the floor line instead of floating mid-wall.
- Wall clock, calendar, and framed prints moved up the wall, clear of the
  fridge; the owner's manual is now a stapled booklet lying on top of the
  fridge (tap it) — the long-press badge still works.
- Battery: device-motion parallax stops whenever the room isn't on screen
  (camera up or app backgrounded) and ambient loops pause in the
  background, so an afternoon in the studio doesn't cost an afternoon of
  battery.
- Prep for release: bundle ID registered, App Store metadata drafted.
- The hall got longer: the lab now lives at its own end of the room —
  swipe toward the red glow on the left (or tap the neon script above the
  fridge) and the page carries you there; tap the door and it zooms in
  and fades to black as you step through.
- The envelope back is anatomically an envelope now: three folded
  triangular flaps (sides, then bottom) under the swinging top flap, an
  interior glimpsed through the V, and the prints pull up out of the V
  opening OVER the opened flap.
- Rotate a crooked shot: a rotate button lives on the stack header and in
  the pickup viewer — stills re-encode 90° clockwise, movies get their
  transform spun, and the copy in Photos is replaced so both stay in sync.
- Reels: every stock can now load as a photo roll or a movie reel (cine
  stocks default to reel), the viewfinder counts the reel's remaining
  seconds live while filming, and running past the end auto-cuts and
  keeps the scene instead of crashing and losing it.
- Fridge magnets pin somewhere new every visit, at fresh crooked angles —
  and if you slam the door five times fast they all fall off (they climb
  back up after a moment, forgiving you).
- Box-up animation is centered where the prints actually are.
- Hanging corridor plants sway on a tap with a leaf rustle.
- Dog pant sits lower in the mix.
- AirPlay projection declares its external-display scene in the app
  manifest so the projector actually claims the second screen.
- Taptics: a real Core Haptics engine — transient clicks tuned per moment,
  and continuous textures the finger rides: the wind lever's film
  resistance rises through the throw, the fridge door rumbles on its
  hinge, the envelope seal fights back as you pull, the developer tray
  murmurs under agitation.
- The camera session now starts only when the camera is on screen — no
  permission prompt at launch, no hot sensor in the studio.
- Tap the wall calendar for the full month: reveal days circled in pen
  (hand-drawn, never quite closing), collected days crossed off, today in
  red, with a penned legend.
- The mail-off mailer is laid out like real mail (validated in the
  simulator this time): sender top-left below the flap line, film stamp
  with postmark top-right, addressed to Revela Lab in script, and the
  READY date stamp landing clean on the lower corner.
- Debug launch args (-showDropOff, -showCalendar) for UX validation.
- Pets, gentler: no more barking — petting the dog gives a soft fur ruffle
  and two warm pants (plus an excited tail-wag burst); ambient collar
  jingles removed; sitting poses rebuilt as single fused silhouettes;
  collars are neck-crossing bands; the cat's tail finally curls (hook
  standing, wrapped around the paws sitting).
- Depth honesty: box/fridge extrusions use solid side walls with
  corner-to-corner connector lines (all eight shoebox corners included);
  shelf items sit ON the plank front; flora sits beside the fridge, never
  under it; vines' crown and terminal leaves attach properly; hanging
  plants grew; corridor pages fit as many shelf rows as the screen affords.
- The Lab is a room now: safelight fixture overhead, believable chemistry
  bottles on a shelf, a real workbench whose trays are basins (not
  buttons), the scanner slides onto the bench, and the doorway into it is
  an actual glowing door at the end of the fridge room under a neon
  "The Lab" script — swipe toward the glow or tap the door.
- The envelope ceremony: arrives address-side up with a random 1¢
  commemorative stamp and postmark, addressed to The Photographer at 36
  Exposure Lane (from Revela Lab, 1 Safelight Way, Darkroom County, F/8);
  flip it, pull the seal, the flap swings, prints slide out — tap them to
  take them. Opened lab envelopes correctly become boxes (live shelf
  state). Boxing up a stack now shows the box receiving them, lid and all.
- Deletion: trash the top print from any stack, or long-press a box on the
  shelf to toss it whole — both offer Photos-library deletion (default
  path) or Revela-only; new saves remember their Photos identities.
- Projector Night, for real: connect AirPlay and the TV renders its own
  projection screen (not a mirror, not just audio) while the phone stays
  the remote; slides fill their mounts with no black bars.
- The system shutter no longer double-fires with ours.
- THE LAB: a proper darkroom behind a safelight-lit door in the studio.
  Bring photos in (photo picker, or "Open in Revela" from any share sheet),
  pick your chemistry from the full stock catalog, drop them in the
  developer, and agitate the tray with your finger — small circles, steady
  hand — while prints reveal on the line, clipped and red-lit. Your
  agitation and the actual pipeline processing gate each other. Then the
  scanner sweeps each print, the envelope is sealed and stamped, and the
  roll lands on the shelf like any other — waiting to be torn open.
- Reveal day is a ritual: developing rolls show an hourglass whose sand IS
  the real develop progress; delivery drops a sealed OPEN ME envelope onto
  the shelf; tearing it open is tactile — run a finger across the flap,
  feel the perforations, watch the flap swing and your prints rise out.
  (Also fixes the casual-roll envelope that couldn't be opened.)
- Video scenes play INLINE on a clean white projection card in the stack —
  no system controls, no chrome collisions; the projector uses the same
  bare playback layer.
- Camera: the stock label moved out of the finder into the control area
  (stays put in landscape); the system shutter sound is suppressed where
  the region allows — the mechanical shutter is the only voice.
- Studio: a CAMERA button appears whenever film is loaded; the "film keeps
  best" copy lives on the fridge note instead of floating in the room; the
  hanging plant's strands anchor into a rim cluster and each ends in a
  leaf; the fridge door has visible thickness when dragged edge-on.

## 0.3.0 — unreleased · "the lived-in pass"
- QA gauntlet round: bark rebuilt as pure formant-swept noise (no
  oscillators — no more rubber band), ambient collar-jingle chirps removed,
  meow softened; extrusions rebuilt as interpolated shell stacks so every
  rounded/8-cornered shape connects corner to corner (fridge, film boxes,
  shoeboxes); pets got layered near/far legs, honest sitting silhouettes,
  and collars that wrap the neck as elliptical arcs; magnets keep below the
  chrome trim; vines start at the pot rim, end in a leaf, and lean away
  from the door (which also draws over the flora now); shelf items obey
  gravity; mugs are cylinders with half-ring handles; books grew; string
  light bulbs flicker when tapped; the shelf hall pages as whole corridor
  bays ("corridor n of n") with hanging plants shrunk clear of the boxes;
  print pickup drags with your finger (shrinking as the room sharpens) and
  flicks away, pinch zooms/pans in place, frame-sourced photos arrive in
  their frames, share is a corner icon feeding the actual file to the
  system sheet; the photo stack pinch-zooms its top print and boxes up via
  the corner button; projector slides stay inside their mounts and an
  AirPlay picker joined the controls; cine stocks now load as fixed-length
  reels (30s/1m/3m) with a countdown clock — hold the shutter until the
  reel runs out.
- Depth done right: all extrusions (fridge cabinet, photo boxes, film
  boxes) now use rounded back-copy shells that follow the retro corners —
  no more parallelogram gaps; the fridge's back is rounded like its front.
- The fridge interior is a fridge: cream liner with shaded walls, and each
  glass shelf has a top plane, front lip, and cast shadow that the film
  boxes actually stand on.
- Wood planks gained a standing surface + edge + shadow; the shelf hall is
  now a corridor (side walls turning toward you, ceiling band) since it
  extends sideways bay by bay.
- Vines climb the fridge flanks, higher with every developed roll, instead
  of pots crowding the floor.
- Collars drawn perpendicular to the neck on both animals (a band around a
  neck, not a sticker on a cheek).
- The woof is now a jittered glottal pulse train — per-cycle pitch
  randomness, breath-heavy, chest+mouth formants. (Sampled audio was
  considered and rejected: the good barks on Wikimedia are CC BY-SA, which
  is a bundling headache for a paid app; synthesis stays licensing-clean.)
- Plant rustle softened to a curtain murmur.
- Universal app: iPad joins (full-screen, all orientations on iPad; iPhone
  stays a portrait camera body); scene elements scale to the space.
- The load ritual is a desk: viewed top-down on warm wood with your laptop,
  a cup of coffee (sometimes tea), notebook and pencil, a plant, and camera
  lenses scattered around — while the box opens, the foil tears, the
  canister drops into the open camera back, the leader threads, and the
  door clicks shut. Half the speed, twice the legibility, adapts to
  portrait and landscape.
- Picking up a print is now literal: the room blurs softly and the bordered
  print zooms into your hand; tap it to lean in, tap the room to set it
  back down. (No more sliding sheet.)
- The fridge room filled in: a July-current wall calendar, a second framed
  print of yours, up to four photo magnets, and the eternal "develop the
  roll!" note pinned to the door.
- Shelf floors: items sit on an even grid (no more center-hugging), the
  resident pets stay clear of the floor captions, and the radio remembers
  whether you left it on.
- The dog's sitting pose rebuilt like the cat's: haunches, planted front
  legs, floor-sweeping tail, head firmly attached.
- Depth & scale pass 2: the fridge is a cabinet (lit top face, shaded side),
  photo boxes are boxes (lid top + side faces), pets are half again bigger,
  knick-knacks and framed photos scaled up to match the room.
- The shelf is now a carousel of floors — swipe sideways to rotate between
  them; shelving never spills into the walkway. Each floor has its own
  residents (cat floors, dog floors, lucky floors get both), its own
  hanging plant placement, and its own knick-knacks.
- Plants everywhere are tappable: leaves shiver with a rustle. Flora fills
  in beside the fridge as the studio matures (pots, then snake plants,
  both flanks by stage three); the hanging vine keeps lengthening with
  every developed roll up to ten.
- Fridge magnet photos honor the shot's orientation (portrait prints hang
  tall) instead of cropping everything landscape.
- Cat rebuilt: proper sitting loaf with attached head, wrapped tail, and
  front paws; collars on both animals sit under the chin with the tag/bell
  at the throat. Door-opening no longer startles the dog — he just ambles
  over to supervise. The bark is now a low, breathy double woof.
- The pet household: dogs come in five breeds (golden retriever, australian
  shepherd, german shepherd, pug, dalmatian) and cats in five coats (gray
  tabby, orange tabby, black, siamese, calico). Your first companion is
  randomized; a new family member is adopted every three developed rolls.
  Nobody ever leaves — the pack takes turns being "about," re-picked each
  visit, so a new arrival reads as a welcome, never a replacement.
- The owner's manual: long-press the REVELA badge on the fridge door. Care
  instructions, the household register, and quiet toggles to keep dogs or
  cats out of the studio if you'd rather work alone. Settings, disguised
  as literature.
- Decor progression: a fresh studio starts with just a plant and the radio.
  The dog moves in after the first developed roll, knick-knack variety
  expands roll by roll (mug → books & jar → rust mug & framed photos), the
  cat at three. The radio is always present in the first rows of the shelf
  — tap to toggle the music — and its spot drifts one slot per five
  developed photos, never far, never hidden.
- The wall clock keeps the user's actual local time; tapping it winds the
  hands a full (correctly geared, 12:1) lap with escapement clatter before
  they settle back on the real time.
- Fridge and frame photos now open as the bordered lab print on the felt
  first — tap the print to lean in to the raw close-up.
- The room is a studio: a cat is adopted at three developed rolls and keeps
  to the shelf floor (sits more than she walks, meows when petted); plants
  grow with every developed roll — fuller pot, a second pot, and a hanging
  vine — capped within reason.
- Captions moved off the floor so nothing collides with the walkway.
- The kitchen is alive: a resident dog roams the floor — walks, sits, wags,
  jingles his collar, yips when you pet him, and scoots clear of the fridge
  door's swing when it opens.
- Every knick-knack is a toy: the radio actually switches the kitchen music
  (dial lamp shows state), mugs clink and jiggle, the cookie-jar lid hops
  and rattles, books thump and lean, the clock spins a lap of ticks, framed
  photos swing on their nail.
- Framed photos (shelf and wall) hold the user's own developed shots,
  hung in the photo's true orientation, and open the zoom viewer on tap.
- Shelf decor now lives in the grid between rolls, dealt from a shuffled
  no-repeat deck instead of forced row bookends. The rug under the fridge
  is gone (what were we thinking).
- Depth pass: gyro parallax across the whole kitchen (wall furniture, fridge,
  plant, shelf contents drift at different depths as you tilt the phone),
  perspective wood floor with converging seams, surface speckle on wall/
  floor/fridge enamel, ambient occlusion at the wall-floor line, room
  vignette, contact shadows planting every object.
- Knick-knacks: the radio (it's what's playing), cookie jar, mugs, leaning
  books between your rolls; string lights over the shelf; wall clock,
  framed print, and a braided rug in the fridge room. The empty shelf is
  furnished too.
- Motion scenes: hold the shutter to film (24 fps; Super 8 stock runs at 18).
  Scenes count as exposures, develop through the full film pipeline frame by
  frame with dancing grain, and come back silent (authentic) or with mic
  audio in a warm vinyl character — chosen when you load the roll.
- The mail-off ritual: finishing an honest roll now rewinds the spool
  (duration scales with frames shot), drops the canister into a padded
  REVELA LAB mailer, stamps the ready date, and sends it off. Casual rolls
  skip the ceremony.
- Projector Night v1: from any photo box, put the roll on the big screen —
  slide mounts, lamp dips, ka-chunk advance, fan hum, auto-carousel. Mirror
  to the TV via AirPlay.
- The kitchen is a room: plaster wall, wood floor, baseboard, a potted
  plant, lamplight. A soft "kitchen radio" loop (procedurally composed,
  voiced like a counter-top radio) plays while you're there.
- The fridge is alive: 1–3 of your own developed prints are pinned under
  magnets, re-dealt every visit. The door follows your finger — pull it
  open, feel the seal pop — and the close thunk lands when the door does.
  Film boxes gained cardboard depth (lid edge, lit top, shaded side, format
  microtext).
- The load ritual: foil tears, canister drops into the camera back, leader
  threads — timed to the sound, no more frozen sheet.
- Photo boxes open with a proper sound (cardboard drag, lid pop, prints
  settling); the floor hints bob and are tappable; labels on the camera
  rotate to face you in landscape (Apple Camera style); rewind sounds are
  slower, warmer, and scale with the film on the spool.
- Photos app delivery is now a single "Revela" album.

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
