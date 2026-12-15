<p align="center">
  <img src="assets/roader_icon_store_512.png" alt="Roader Icon" width="128" />
</p>

# Roader

A procedural road, bridge, and sidewalk builder plugin for **Roblox Studio**.

Built by **Andri Hermawan** (`@Andri_Hermawan2` on Roblox · [`@MazeAndri`](https://github.com/MazeAndri) on GitHub) from Indonesia, expanding upon the MIT-licensed [`stravant/roblox-roadhelper`](https://github.com/stravant/roblox-roadhelper) foundation by Mark Langen (`@stravant`).

## Requirements

Roader relies on Roblox Studio's **`ProceduralModel`** instance. Before using the plugin, make sure **Procedural Models** is enabled under **File → Beta Features** in Roblox Studio.

## What Roader Adds

- **Four procedural segment types:**
  - `StraightRoad` — lightweight single-part straight road geometry with grade and thickness-taper support.
  - `CurveRoad` — smooth curved, graded, and banked road decks built from tight seam-free wedges.
  - `RoadIntersection` — automatic T and X junctions with curved sidewalk corners, continuous edge markings, and skewed-angle auto-sizing.
  - `BridgeRoad` — flat-locked bridge spans with four superstructure styles (`Girder`, `Truss`, `Arch`, `CableStayed`) and three civil pillar styles (`Pier` with tapered pier caps and bearings, `Cutwater` river wall piers with pile caps, and masonry `Arch` viaducts with mitered wedge arch rings, flush end abutments, and stone cornices).
- **Precision handles & alignment:** 3D `DraggerFramework` handles, live drag-to-extend, joint auto-snapping, `Auto Snap Straight`, 1-click `Snap Straight` / `Level`, and exact `Node Position (X, Y, Z)` editing.
- **Solid thickness & smooth tapering:** Bottom-anchored `Road Thickness` (up to 120 studs, growing upward from `Y = 0`) plus 1-click `Smooth Taper` to blend mismatched thicknesses cleanly across connected joints.
- **Sidewalks, markings & props:** Configurable left/right/both sidewalks with two-tone striped curbs, tile joints, sidewalk markers, independent `Center` / `Side` / `Edge` lane markings with dash sizing, guardrails, and roadside props (`Lamp`, `Bollard`).
- **Terrain & production tools:** `Snap Node to Terrain`, bridge-aware `Carve & Fill Terrain` (never fills dirt beneath bridges), and `Bake Roads` to convert procedural segments into static `Model`s ready for live places.

## Installation

### Roblox Creator Store (Free)
Install **Roader** directly for free from the Roblox Creator Store.

### Build Locally from Source
```powershell
python build_plugin.py
```
This packages `build/Roader.rbxmx` (including `Src/ThirdPartyLicenses`) and copies it straight into `%LOCALAPPDATA%\Roblox\Plugins\Roader.rbxmx`. Reopen your place in Roblox Studio to load the plugin under the **Plugins** tab.

## License & Attribution

See [LICENSE](LICENSE) for the full text (also bundled inside every `.rbxmx` build at `Src/ThirdPartyLicenses`).

- **Commercial Roblox games allowed:** Everything you generate or bake with Roader belongs 100% to you and may be used in monetized Roblox experiences without restriction.
- **Free to modify:** You may download, study, edit, and upgrade Roader from this repository for personal or internal studio use.
- **No reselling / re-uploading:** Roader's original additions and builds may not be resold or re-uploaded as a plugin on the Roblox Creator Store or other marketplaces without written permission.
- **Upstream credits:** Original code derived from [`stravant/roblox-roadhelper`](https://github.com/stravant/roblox-roadhelper) (Copyright 2025 Mark Langen `@stravant`) and bundled packages (`DraggerFramework`, `GoodSignal`, `React-Lua`, `Promise`, `Roact`) remain under their respective MIT and Apache 2.0 licenses.

## Support (Optional)

Roader is free for everyone. If it saves you time on your builds and you want to support future updates from Indonesia:

- **Global (USD / Card / PayPal):** *(add your Ko-fi link here)*
- **Indonesia (IDR / QRIS / E-Wallet):** *(add your Mayar / Trakteer / Saweria link here)*
- **Roblox (50 Robux Tip):** *(add your Roblox Tip Jar Gamepass link here)*
