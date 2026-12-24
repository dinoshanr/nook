# Nook

A small macOS app that lives in the MacBook notch. Hover over the notch and it opens into a panel. The first module is a world clock.

## What it does

- Shows one city's time beside the closed notch
- Shows a card for each city when open, colored by the local time of day
- Add, remove and undo cities, and click a card to choose the one beside the notch
- Optional open at login

## Build and run

You need an Apple silicon Mac with macOS 14 or later, and Xcode or its Command Line Tools.

```bash
./build.sh
open Nook.app
```

Nook has no Dock icon. To quit, open the panel and click the power button.

## Add a module

1. Create a file in `Sources/Modules` with a type that conforms to `NotchModule`. `ClockModule.swift` is an example.
2. Add it to `allModules` in `Sources/Module.swift`.
3. Run `./build.sh` again.

Tabs appear once there are two or more modules.

## Checks

```bash
./Nook.app/Contents/MacOS/Nook --selftest
```
