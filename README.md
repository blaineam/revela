<p align="center">
  <a href="https://wemiller.com/apps/revela/"><img src="docs/readme/icon.png" width="128" height="128" alt="Revela's app icon"></a>
</p>

<h1 align="center">Revela</h1>

<p align="center"><b>Shoot film. Wait for it.</b></p>

<p align="center">
  <a href="https://apps.apple.com/app/id6791874917"><img src="docs/readme/app-store.png" height="44" alt="Get Revela on the App Store"></a>&nbsp;
  <a href="https://wemiller.com/apps/revela/"><img src="docs/readme/website.png" height="44" alt="See more on the website"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.webp" width="100%" alt="Four Revela screens on an iPhone: an open fridge full of film boxes with a dog beside it, the camera finder, a sealed envelope from the lab, and the red-lit darkroom">
</p>

There's a mint fridge in your phone, and it's full of film. Pick a box, load the camera and shoot the roll without seeing a single frame. Then mail it to the lab and find something else to do. Patience is a feature here.

Revela runs on iPhone and iPad. It needs no account, and your photos never leave your devices. The lab is a very small one, and it's inside the app.

## What's in the fridge

- **Twelve film stocks.** Slides, drugstore color, black and white, instant film and movie reels, from seven decades of photography.
- **Honest Mode.** No preview, no peeking, and no changing film halfway through a roll. You get a finder, a wind lever and a frame counter.
- **Real waiting.** Rush takes an hour, Overnight takes a night, and Send-away takes three days. In a hurry? Casual mode keeps the look and skips the wait.
- **An envelope to open.** Flip it over, pull the seal and meet your photos for the first time. Full-size prints land in your Photos library.
- **Movies too.** Cine film shoots short reels at 24 frames a second, or a jumpier 18. Finished rolls play on your TV over AirPlay.
- **A darkroom down the hall.** Keep shooting and a red light comes on. Behind that door, you develop photos you already have into any stock.

## Get it

[Revela is on the App Store](https://apps.apple.com/app/id6791874917) for iPhone and iPad, with iOS or iPadOS 18 or later. You buy it once, and everything is included.

## Build it yourself

You need a Mac with a current version of Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen), which writes the project file for you.

```sh
brew install xcodegen
git clone https://github.com/blaineam/revela.git
cd revela
xcodegen generate
open Revela.xcodeproj
```

Choose your own team under Signing, then press Run. The Simulator has no lens, so use a real iPhone to take pictures.

Want to know how a photo turns into a frame of 1954 slide film? [How Revela works](docs/HOW-IT-WORKS.md) opens the lab door.

## Lend a hand in the darkroom

Bugs, ideas and pull requests are all welcome. [Open an issue](https://github.com/blaineam/revela/issues), or read [how to contribute](CONTRIBUTING.md) first. We keep things friendly here, and the [code of conduct](CODE_OF_CONDUCT.md) says how. For a security problem, please use **Report a vulnerability** on the Security tab.

## License

Revela's code is free software under the [GNU AGPL, version 3 or later](LICENSE). Read it, learn from it, change it and share it, as long as you pass the same freedoms on.

The name, icon and artwork stay with Revela, and [TRADEMARKS.md](TRADEMARKS.md) explains what that means for a fork. Parts made by other people keep [their own licenses](THIRD-PARTY-NOTICES.md).

<p align="center"><sub>Made by <a href="https://wemiller.com">Blaine Miller</a>, along with <a href="https://wemiller.com/apps/">a whole family of apps</a>.</sub></p>
