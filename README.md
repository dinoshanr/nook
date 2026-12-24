# Nook

A small macOS app that lives in the MacBook notch. Hover over the notch and it opens into a panel. The first module is a world clock.

## What it does

- Shows one city's time and temperature beside the closed notch
- Shows a card for each city when open, colored by the local time of day
- Shows the current weather for each city, in your Mac's temperature unit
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

## Weather and privacy

Weather data by [Open-Meteo.com](https://open-meteo.com/), used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Their free service is for non-commercial use.

Nook sends Open-Meteo the names and map positions of the cities you add. It never asks for your own location. The clocks work without the internet.

## Checks

```bash
./Nook.app/Contents/MacOS/Nook --selftest
```
