# shio 潮

**The tide at your coast, in the terminal.**

shio shows your stretch of shore from the side: dunes, a long beach, a pier, a boat on the water, and the sea at its real height right now. As the tide goes out over the hours, the water slides down the beach and the wet sand appears. When it comes back in, the beach goes under again. Waves follow the real swell, gulls cross the sky, and when the Moon is up a faint line runs from it down to the water, the pull that moves the sea.

Underneath is today's tide as a curve, with a marker for now, and one line: *↑ rising · +0.28 m · high tide in 3 h 53 m (14:22, +0.68 m)*.

![a rising tide on a winter morning](docs/preview.png)

![the same shore at dusk, and at the night's low tide under a full moon](docs/day.png)

## Install

**macOS 13 or later**, Apple Silicon or Intel, in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/binaryofbaaj/shio/main/install.sh | sh
shio --city Kamakura      # once: the coast you want to watch
shio
```

**Windows 10 or 11**, in PowerShell or Windows Terminal:

```powershell
irm https://raw.githubusercontent.com/binaryofbaaj/shio/main/install.ps1 | iex
```

**From source:** `git clone https://github.com/binaryofbaaj/shio && cd shio && make install` (on Windows, with [Swift](https://www.swift.org/install/windows/) installed: `.\build.ps1`)

**Uninstall:** `rm ~/.local/bin/shio && rm -rf ~/.config/shio ~/Library/Caches/shio` (on Windows: `Remove-Item -Recurse $env:LOCALAPPDATA\Programs\shio`)

## Use

```sh
shio                      # the sea now (r fetches again, q quits)
shio --line               # 🌊 ↑ rising +0.23 m · high 04:22
shio --here 35.3,139.55   # set the coast by coordinates
shio --once               # print once
```

If you live inland, pick any seaside town you love. shio will tell you if there's no open sea near the place you set.

## Where the tide comes from

Sea levels come from [Open-Meteo](https://open-meteo.com/)'s free marine model (no account or key), every 15 minutes over a few days. shio sends only your coast's coordinates, rounded to two decimals, and keeps the answer for three hours, so it works offline for a while.

It's a global model, not a harbour tide table: good for watching the sea breathe, **not for navigation**. Local harbours and estuaries can differ by many minutes and centimetres. Highs and lows are where the curve turns, refined between the 15-minute points.

The Moon's phase is worked out on your Mac. Near full and new moon you get **spring tides** (the biggest range), and near the quarters **neap tides** (the smallest).

## Build

```sh
make            # .build/shio
make install    # ~/.local/bin/shio
make dist       # universal release package: dist/shio-macos.tar.gz
.\build.ps1 -Package   # Windows release package: dist\shio-windows-x64.zip
```
