# Roader — Procedural Road & Side Path Plugin for Roblox Studio

Plugin Roblox Studio orisinal untuk membangun jalan parametrik berbasis **`ProceduralModel`** native Roblox dengan ketebalan padat ke bawah (`RoadThickness`), **Side Path / Trotoar** yang menancap penuh ke bawah, **Lane Markings**, **Guardrail**, **Roadside Props**, integrasi **Terrain (Snap & Carve/Fill)**, serta **Bake to Static Model**.

## Struktur Kode (`E:\Roader-Plugin`)
- `src/Main.server.luau` — Entry point toolbar plugin, siklus aktif/tutup, Undo/Redo hook.
- `src/Modules/RoadPresets.luau` — Registry template jalan (v1: `PebblePath`, siap ditambah preset baru).
- `src/Modules/RoadMath.luau` — Matematika Cubic Hermite Spline 3D, orientasi `Direction / Grade / Bank`, & adaptive subdivision.
- `src/Modules/RoaderGeneratorSource.luau` — Source self-contained `ProceduralModel` (`RoaderGenerator`) yang dipasang otomatis ke `ReplicatedStorage.RoaderGenerators.RoaderGenerator`.
- `src/Modules/RoadNetwork.luau` — Manajemen segmen, persimpangan `T`/`X`, Shared Node Auto-Snap, Extend, & Bake.
- `src/Modules/TerrainTools.luau` — `Snap Node to Terrain` & `Carve/Fill Terrain` dengan dukungan `ChangeHistoryService`.
- `src/Modules/GizmoController.luau` — Node spheres, Move Handles, Rotate ArcHandles, & Extend Cones di 3D viewport.
- `src/Modules/RoaderUI.luau` — Floating draggable UI panel (`CoreGui`).

## Cara Install Sebagai Local Plugin di Roblox Studio
1. Buka Place pengembangan **`Roader`** (`placeId: 88718148988651`).
2. Di Explorer, buka **`ServerStorage` → klik kanan folder `Roader`** → pilih **`Save as Local Plugin...`**.
3. Simpan sebagai `Roader.rbxm` di folder default (`%LOCALAPPDATA%\Roblox\Plugins`).
4. Tab **`Plugins`** kini menampilkan tombol **`Roader`** — klik untuk membuka panel dan mulai membuat jalan di Place mana pun (termasuk Place 2 Prolog & Place 3 Main World LORD)!
