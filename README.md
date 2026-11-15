# Lumen

A clock screen saver for macOS. Each theme pairs a slow, grainy gradient artwork with its own
typography, and sets the time on the system's Liquid Glass.

![The artworks](docs/artworks.png)

*The artworks, without the clock. Top row: Meridian, Atelier, Spectra, Drift. Middle: Marble,
Furnace, Press, Cobalt. Third: Dusk, Dunes, Prism, Mercury. Last: Contours.*

## Requirements

- macOS 26 or later (Liquid Glass is a system material from macOS 26)
- The release build is for Apple silicon; on an Intel Mac, build from source
- Xcode command-line tools, to build from source

## Install

**From a release:** download `Lumen.saver.zip` from the
[Releases](../../releases) page, unzip it and double-click `Lumen.saver`. macOS offers to install it.
The build is signed locally and not notarised, so the first time you may need to allow it under
System Settings › Privacy & Security.

**From source:**

```bash
./build.sh install
```

Then choose **Lumen** in System Settings › Wallpaper › Screen Saver. **Options** opens the settings
panel.

## Themes

| Theme | Artwork | Clock |
| --- | --- | --- |
| Meridian | Paint vortex | Light numerals on a glass panel |
| Atelier | Brush strokes on paper | The time written as a sentence |
| Spectra | Holographic foil band | Bold numerals on a glass panel |
| Drift | A ribbon on cream paper | Small time in the corner |
| Marble | Poured acrylic | Two glass tiles, condensed digits |
| Furnace | Cut-paper heat map | Condensed digits in a hairline frame |
| Press | Halftone print | Monospaced time and an information strip |
| Cobalt | Colour field with a warm glow | Very large wide digits |
| Dusk | Soft colour pools | Rounded numerals with a glass date pill |
| Dunes | Layered waves | Thin time, top left |
| Prism | Glass ribbons | Light numerals on a glass panel |
| Mercury | Liquid metal | Two glass tiles |
| Contours | Fine contour lines on black | Bold numerals on a glass panel |

Every theme has three or four colourways, and you can give any theme a different clock style.

## Settings

- **Theme** — colourway; clock style (any of the ten clock layouts on any theme); stay on one theme, cycle or shuffle, and how often; which themes take part
- **Clock** — 12/24-hour, seconds, date and place labels, size, regular or clear glass
- **Burn-in protection** — Off, Standard or Strong (see below)
- **Picture** — speed, energy, grain, brightness, dim at night, quality, 30/60 fps

### Burn-in protection

- **Standard** drifts the clock a little, continuously.
- **Strong** is meant for OLED. The clock roams much further, moves to a new spot every two minutes,
  slowly changes size and is drawn slightly dimmer.

For long sessions on an OLED panel, also turn on theme rotation, and let the display sleep after a
while. No screen saver removes wear entirely.

## Companion app

`Lumen.app` shows the screen saver in a window, for trying themes.

```bash
./build.sh run
```

| Key | Action |
| --- | --- |
| `←` `→` | Previous / next theme |
| `C` | Next colourway |
| `S` | Next clock style for this theme |
| `F` | Full screen |
| `⌘,` | Settings |

The app and the installed screen saver keep separate settings.

## Building

```bash
./build.sh            # build build/Lumen.saver, build/Lumen.app and the render tool
./build.sh install    # build and install the screen saver for the current user
./build.sh run        # build and open the companion app
./build.sh tool       # build only the artwork render tool
```

There is no Xcode project; `build.sh` calls `swiftc` directly.

## How it works

- **Artworks** are Metal fragment shaders in `Resources/Scenes/*.msl`, compiled at launch. Each file
  starts with comment lines giving its name, grain and colourways.
- **Themes** (`Sources/Core/Theme.swift`) pair an artwork with a layout.
- **Layouts** (`Sources/Core/ThemeOverlay.swift`) are SwiftUI views drawn over the Metal view; glass
  panels use `glassEffect`.
- `build/lumen-render` renders any artwork to a PNG, which is the quickest way to check a shader:

```bash
build/lumen-render swirl --out /tmp --colorway 1 --time 60
```

### Adding an artwork

Create `Resources/Scenes/myart.msl`:

```c
// name: My Art
// blurb: One short line
// order: 20
// grain: 0.6
// colorway: Night, 0A0822, 4B3BFF, B06CFF, FFC9F2, FFFFFF, dark

static float3 scene(float2 uv, float2 p, float t, Uniforms u) {
    return mix(u.colorA.rgb, u.colorB.rgb, uv.y);
}
```

A colourway is a name, four shader colours, the colour for type drawn over it, and `dark` or `light`.
Then add a `Theme` entry that uses it.

## Layout

```
Sources/Core     renderer, artwork loading, themes, clock layouts, settings model
Sources/UI       settings panel
Sources/Saver    screen saver entry point
Sources/App      companion app
Resources/Scenes artwork shaders
Tools/render     offscreen artwork renderer
Extras           earlier scenes and clock faces, not built
```
