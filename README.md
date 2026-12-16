<p align="center">
  <img src="assets/roader_icon_store_512.png" alt="Roader Icon" width="128" />
</p>

# Roader

A procedural road, highway, bridge, and sidewalk builder plugin for **Roblox Studio**.

Built by **Andri Hermawan** (`@Andri_Hermawan2` on Roblox · [`@MazeAndri`](https://github.com/MazeAndri) on GitHub) from Indonesia, expanding upon the MIT-licensed [`stravant/roblox-roadhelper`](https://github.com/stravant/roblox-roadhelper) foundation by Mark Langen (`@stravant`).

## Requirements

Roader relies on Roblox Studio's **`ProceduralModel`** instance. Before using the plugin, make sure **Procedural Models** is enabled under **File → Beta Features** in Roblox Studio.

## What Roader Adds

- **Four procedural segment types:**
  - `StraightRoad` — lightweight straight road geometry with grade, thickness taper, per-endpoint width/lane/sidewalk transitions, and full Highway mode.
  - `CurveRoad` — smooth curved, graded, and banked road decks built from tight seam-free wedges with width/lane transitions and full Highway mode.
  - `RoadIntersection` — automatic T and X junctions with curved sidewalk corners, continuous edge markings, skewed-angle auto-sizing, and sidewalk-to-sidewalk zebra crosswalks.
  - `BridgeRoad` — flat-locked bridge spans with Highway median/shoulder support, four superstructure styles (`Girder`, `Truss`, `Arch`, `CableStayed`), and three civil pillar styles (`Pier`, `Cutwater`, and masonry `Arch` viaducts).
- **Full Highway System (`v1.2.0`):**
  - 3D **Center Median** (`Off` / `Jersey` concrete barrier / `Guardrail` double steel rail / `Island` raised curbed planter) with configurable width, material, and **Median Props** (`Double Lamp`, `Reflector`).
  - Paved **Hard Shoulder** (emergency lane) rendered flush with zero Z-fighting and automatic outer `Edge` marking placement, plus selectable **Outer Barrier Style** (`Metal` W-beam / `Jersey` concrete).
  - Ready-to-use **`Highway` Preset** (10-lane divided expressway with Jersey median, shoulders, and synced lamps) and 1-click **`Apply Highway Style`** button.
- **5-Tab Obsidian Studio UI & 3D Viewport Gizmos (`v1.2.0`):**
  - Compact sticky 5-tab interface (`Road | Style | Edge | Build | Tools`) that replaces long vertical scrolling in both floating and docked panels.
  - Redesigned **3D Obsidian Sculpted Viewport Gizmos** — symmetric radial fan badges (`Curve Left`, `Intersection`, `Straight`, `Bridge`, `Curve Right`) with 90° curved turn arrows, miniature 3D arch bridge icon, hover guide line & Obsidian tooltip pill, plus a sleek camera-facing **Obsidian Core** center node.
- **Precision alignment & smooth transitions:** Live drag-to-extend, joint auto-snapping, `Auto Snap Straight`, 1-click `Snap Straight` / `Level`, exact `Node Position (X, Y, Z)`, bottom-anchored `Road Thickness` (up to 120 studs) with 1-click `Smooth Taper`, and per-node `Lane Count` / `Lane Width` / `Sidewalk Width` tapering (`Smooth` C1 / `Linear`).
- **Sidewalks, flush markings, crosswalks & unified props:** Configurable sidewalks with striped curbs, tile joints, and sidewalk markers; flush `0.05`-stud `Center` / `Side` / `Edge` markings & 3D **`Zebra` Crosswalks** with **Stop Line** modes (`Off` / `Full` / `Left` LHD / `Right` RHD); and unified cylindrical cobra-head **Street Lamps** & **Bollards** using symmetric spacing math with `Prop Side` (`Both` / `Zigzag` / `Left` / `Right`).
- **Terrain & production tools:** `Snap Node to Terrain`, bridge-aware `Carve & Fill Terrain` (never fills dirt beneath bridges), and `Bake Roads` to convert procedural segments into static `Model`s ready for live places.

## Installation

### Roblox Creator Store (Free)
Install **Roader** directly for free from the [Roblox Creator Store](https://create.roblox.com/store/asset/124928101201987).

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
