# What's free and what's sold (from 1.2.0)

| | Free | Sold |
|---|---|---|
| Film | One stock, chosen once and for good, as many rolls as wanted | The other eleven, $1.99 each |
| Lab | Overnight and Send-away | One-hour lab $0.99. Instant developing ("Honest roll" off) $2.99, and it includes the one-hour lab |
| Darkroom | Opens by itself after ten developed rolls | Open right away, $3.99 |
| Everything | | $14.99, with every film and feature added later |

Each is a one-time purchase. Miller Suite, Player Won and Ultimate plans include all
of it, whichever app they were bought in. Prices in the app always come from the App
Store. The dollar amounts here are only what to enter in App Store Connect.

## Rules the code keeps
- **Earlier buyers keep everything.** `RevelaShop.earlierBuyers` reads the App Store's
  original purchase: builds below 40 (or the Mac version 1.2.0) are earlier buyers.
- **Nothing already in someone's hands is taken away.** A loaded roll is never locked,
  a developed print stays, and a darkroom that opened before stays open.
- **Nothing is locked and no price shows until the App Store has answered once.** After
  that the last answer is remembered, so the app works offline.
- **The free film is chosen once.** The choice is confirmed before it's made.
- Ten rolls is `RevelaAccess.rollsToOpenDarkroom`. It counts rolls ever developed, so
  throwing one away doesn't set it back.

## Where it lives
`Revela/Sources/Store`: `RevelaAccess` (the rules, no StoreKit), `RevelaGate` (what this
person has), `RevelaShop` (buying, restoring), `RevelaPlansView` (THE FILM COUNTER: Revela's
pictures, words and prices for the shared `SuiteShowcaseView`), `PlansArt` (the pictures),
`FilmChoiceView` (the free film, and one film for sale), `RevelaOffer` (which screen
opens for which lock).

The plans screen is the shared paywall from MillerSuite (`Sources/MillerSuite/Showcase`).
This branch needs a MillerSuite copy that has it: refresh `Packages/MillerSuite` with
`scripts/sync-miller-suite.sh` first. The app icons in `Assets.xcassets/SuiteIcons` are only
for the pictures of the three plans. No icon may show twice in one picture.

## Purchases to create
`docs/purchases.json` holds the sixteen one-time purchases with names and descriptions
in all nine languages. `RevelaUITests/Suite.storekit` is the test copy.
Also needed: Player Won Monthly and Yearly
(`com.blaineam.revela.suite.playerwon.monthly`, `.yearly`) in the Miller Suite group,
at the price they have in the other games. The $9.99 and $79.99 in the test copy are
placeholders.

## Release order
1. Check that no build sold for money is numbered 40 or higher, and that
   `earlierBuyers.freeSince` isn't later than the day the price drops.
2. The version goes through review at today's price, on manual release.
3. After approval: price to free first, then release.
