# Roader v2.0 — Procedural Road, Solid Thickness & Side Path Plugin for Roblox Studio

Fork kustomisasi berlisensi **MIT** dari [`stravant/roblox-roadhelper`](https://github.com/stravant/roblox-roadhelper) *(Copyright 2025 Mark Langen `@stravant`, lihat file [LICENSE](LICENSE))*, di-*fine-tune* khusus untuk kebutuhan map building **LORD** dan map Roblox modern lainnya.

## Fitur Utama & Peningkatan dari RoadHelper
- **100% DraggerFramework & Geometri Dual-Mode**:
  - Gizmo ujung jalan presisi: bola putih pusat, panah Move RGB besar keluar, cincin Rotate tipis di dalam, 4 tombol Extend (Putih Lurus, Kuning Kiri/Kanan, Biru `+` Persimpangan), drag-to-extend live, dan auto-snap joint!
  - Jalan lurus memakai **`Part`** kotak tunggal super hemat; jalan melengkung/miring/tanjakan/banking memakai **`WedgePart`** segitiga 3D rapat tanpa celah & tanpa Z-fighting; **tanpa** kotak wireframe `12×12×12` aneh!
- **`Road Thickness` (Size Padat ke Bawah `-Y`)**:
  - Ketebalan jalan tidak lagi terkunci tipis `0.2` stud — bisa diatur `0.2 .. 120` studs memanjang murni ke arah bawah `-Y` tanpa menggeser elevasi atas permukaan jalan!
- **Side Path / Sidewalk Lengkap**:
  - `Side Path Width`, `Side Path Height` (tinggi curb), dan `Side Path Sides` (`Both` | `Left` | `Right`) dengan dinding bawah turun penuh sejajar dasar `Road Thickness`!
- **UI Rapi Sesuai Kebutuhan**:
  - Mulai dari **1 Template Dasar (`Pebble Path`)** di `src/Presets.lua` (modular, siap ditambah preset baru).
  - Tanpa `Have skirt` & tanpa `Detail Level`.
  - Dilengkapi **`Lane Markings`** (`None` | `Parts` | `Textured`), **`Guardrail`** (`None` | `Left` | `Right` | `Both`), dan **`Auto Props`** (`None` | `Lamp` | `Bollard` + `Prop Spacing`).
- **Terrain & Produksi Tools**:
  - **`Snap Node to Terrain`** (menempel kontur `Workspace.Terrain` + otomatis selaraskan `Grade`).
  - **`Carve & Fill Terrain`** (potong tanah di atas jalan & timbun tanah di bawah dasar ketebalan jalan dengan Undo `Ctrl+Z`).
  - **`Bake to Model`** (konversi `ProceduralModel` ke `Model` statis ringan untuk Place produksi).

## Build & Install Cepat (1 Detik)
```powershell
python E:\Roader-Plugin\build_plugin.py
```
Skrip otomatis mem-build `E:\Roader-Plugin\build\Roader.rbxmx` dan menyalinnya langsung ke `%LOCALAPPDATA%\Roblox\Plugins\Roader.rbxmx` (tutup & buka ulang Place di Roblox Studio agar plugin baru langsung aktif di tab **Plugins**!).
