# Warren Brand

## Core Concept

The icon is a slanted `W` built from four tapered straight strokes on a
charcoal tile. The inner two strokes are bright polished silver and the outer
two are darker brushed metal, so the W reads as one machined part with depth
but no fake bevels.

- The strokes are the original Warren mark (August 2026), refit to the macOS
  tile: an n = 5 superellipse with the W centered inside the safe area.
- The master adds a top-left radial light on the tile, a faint inner rim and
  a soft drop shadow under the strokes. The compact and micro sources drop all
  three and use two flat metal tones so the W stays crisp at 32 and 16 px.

## Source Files

- `warren-app-icon.svg`: 1024 × 1024 master source with a radial tile
  gradient, used at 64 px and above.
- `warren-app-icon-32.svg`: native 32 × 32 version on a flat tile, with flat
  two-tone strokes and the W slightly larger for crisp small rendering.
- `warren-app-icon-16.svg`: native 16 × 16 micro version, drawn the same way
  as the compact source.
- `warren-app-icon.png`: 1024 × 1024 preview and general bitmap. The iOS
  welcome screen (`WarrenMark`) and the onboarding site (`Onboarding/public`)
  are rendered from the same sources.
- `Warren.icns`: macOS app icon. The sources are full-bleed tiles; the
  generator places them on the macOS icon grid (an 824 px tile inside a
  1024 px canvas, margins rounded to whole pixels at 16 and 32 px) so the icon
  matches other apps in the Dock. Web icons keep the full-bleed tile.
- `dmg-background.svg`: 660 × 420 disk image window background with the drag
  hint and the first-launch approval steps. `scripts/build-dmg.sh` places the
  icons on the slots it draws; keep the two in sync. The generator renders
  `dmg-background.png` and `dmg-background@2x.png`.
- `menubar-black.svg` / `menubar-white.svg`: the four strokes in one color
  on a transparent background, filling the canvas so the W stays visible at
  18 pt; AppKit recolors the template automatically for light and dark menu
  bars.
  `scripts/build-app.sh` installs `menubar-black-18.png` /
  `menubar-black-36.png` into the app bundle as `menubar-template.png` and
  `menubar-template@2x.png`.

While the daemon is running, the menu bar item also shows a small breathing
status dot (agent activity green, `#7ec699`) in the bottom-right corner; it is
outlined by a thin charcoal ring for contrast and hidden in every other
state.

After modifying any source file, regenerate the derived assets:

```sh
mise run brand:assets
mise run web:build
```

The first command generates the macOS iconset, ICNS, menu bar templates, Web
and onboarding favicons, PWA PNGs and the iOS icons; the second builds `Web/public/` into `Web/dist/`. Derived files must not
be edited by hand.

## Colors

| Use | Value |
| --- | --- |
| Tile gradient (master) | `#2a2724` → `#1a1816` → `#0f0e0d` |
| Tile (32/16 px) | `#1c1a18` |
| Bright strokes (master) | `#7b756a` → `#fcfaf5` → `#57524a` |
| Dark strokes (master) | `#8a8376` → `#c4bdb0` → `#5e584f` |
| Bright / dark strokes (32/16 px) | `#ebe6dc` / `#948d80` |

The tile is the path marked `data-tile="fill"`; the generator swaps it for a
full square when it renders the opaque iOS icons, because iOS applies its own
mask.

## Alternate Colorways

Charcoal is the default. `Alternates/` holds the same mark in four other
colorways for the App Icon setting: `caramel` (silver W on caramel brown),
`ember` (ivory W on an ember tile), `paper` (graphite W on warm white) and
`cream` (copper W on cream). Each keeps the master's geometry, tile light,
rim and shadow, recolored, and is a 1024 × 1024 master source with a rendered
PNG beside it.

`mise run brand:assets` also renders, for every colorway including charcoal,
the Dock image the desktop app swaps in at runtime
(`Packages/Desktop/Sources/WarrenDesktop/Resources/app-icon-<colorway>.png`,
on the macOS icon grid), and, for each alternate, a single-size iOS alternate
icon set (`AppIcon-<Colorway>.appiconset`). The desktop app only replaces the
running Dock icon; Finder keeps the bundled charcoal icon, because rewriting
the bundle's icon would break its code signature. On iOS the system stores
the choice and shows its own confirmation.
