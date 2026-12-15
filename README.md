# Roader — Procedural Road, Bridge & Sidewalk Builder for Roblox Studio

Plugin **Roblox Studio** untuk membangun jalan lurus, tikungan/tanjakan, persimpangan T/X, dan jembatan sipil secara prosedural dengan kontrol gizmo 3D presisi.

> **Credits & Attribution**: Roader dibangun di atas fondasi open-source berlisensi **MIT** dari [`stravant/roblox-roadhelper`](https://github.com/stravant/roblox-roadhelper) *(Copyright 2025 Mark Langen `@stravant`)* dengan penambahan & perombakan besar-besaran pada generator jalan, jembatan (`BridgeRoad`), ketebalan jalan, trotoar, marka, alat terrain, dan antarmuka UI Obsidian.

---

## Prasyarat Penting (Roblox Studio)
Roader menggunakan instance **`ProceduralModel`** milik Roblox Studio. Pastikan fitur Beta **`ProceduralModel`** (atau *Procedural Models*) sudah aktif di menu **File → Beta Features** di Roblox Studio sebelum memakai plugin ini.

---

## Fitur Utama & Peningkatan Orisinal Roader
- **4 Tipe Segmen Prosedural**:
  - **`StraightRoad`**: Jalan lurus hemat part (`Part` kotak + dukungan tanjakan & *thickness taper*).
  - **`CurveRoad`**: Jalan lengkung, tanjakan, dan *banking* halus berbasis `WedgePart` rapat tanpa celah & tanpa Z-fighting.
  - **`RoadIntersection`**: Persimpangan T & X otomatis lengkap dengan sudut trotoar melengkung, marka tepi, dan auto-sizing sudut miring.
  - **`BridgeRoad`**: Segmen jembatan terkunci rata & lurus dengan 4 gaya struktur atas (`Girder`, `Truss`, `Arch`, `CableStayed`) serta 3 gaya pilar sipil (`Pier` bulat/kotak + `PierCap` meruncing + `Bearing`, `Cutwater` sungai + `Pile Cap`, dan `Arch` viaduct bata/batu penuh dengan *mitered arch ring*, abutmen ujung rata, dan *stone cornice*).
- **Gizmo & Presisi Transformasi**:
  - Gizmo 3D `DraggerFramework` (panah Move RGB, cincin Rotate, tombol Extend Lurus/Lengkung/Persimpangan/Jembatan, *drag-to-extend*, dan *auto-snap joint*).
  - **`Auto Snap Straight`** magnet + tombol 1-klik `Snap Straight` / `Level`.
  - **`Node Position (X, Y, Z)`** untuk input koordinat tepat & simetri presisi.
- **Ketebalan Jalan & Smooth Taper**:
  - `Road Thickness` hingga 120 studs dengan jangkar dasar konsisten (`Y = 0` di bawah jalan, menebal ke atas) + tombol **`Smooth Taper`** C1 untuk menyambung mulus dua segmen berbeda ketebalan.
- **Sidewalk & Marka Modular**:
  - Trotoar lengkap (`Both`/`Left`/`Right`, kanstin 2 warna, `Tile Joints`, dan `Sidewalk Marker`).
  - Marka `Center` / `Side` / `Edge` independen dengan kontrol `Dash Length` & `Dash Gap`, plus `Guardrail` dan `Auto Props` (`Lamp` / `Bollard`).
- **Terrain & Produksi Tools**:
  - **`Snap Node to Terrain`**, **`Carve & Fill Terrain`** *(otomatis melindungi area bawah jembatan agar tidak tertimbun)*, dan **`Bake Roads`** menjadi `Model` statis ringan siap produksi.
- **UI Obsidian Studio**: Panel bertema gelap modern dengan kartu collapsible, tab rapi, dan tooltip bantuan terpadu.

---

## Instalasi & Build Lokal
### Cara 1 — Dari Roblox Creator Store *(Gratis)*
Cari **Roader** di Roblox Creator Store dan klik **Install** *(gratis)*.

### Cara 2 — Build Lokal dari Source GitHub
```powershell
python build_plugin.py
```
Skrip otomatis mem-build `build/Roader.rbxmx` (termasuk notice lisensi `Src/ThirdPartyLicenses`) dan menyalinnya ke `%LOCALAPPDATA%\Roblox\Plugins\Roader.rbxmx`. Tutup lalu buka ulang Place di Roblox Studio agar plugin aktif di tab **Plugins**.

---

## Lisensi & Aturan Pemakaian
Lihat detail lengkap di [LICENSE](LICENSE) (juga dibundel otomatis di dalam `Roader.rbxmx` pada `Src/ThirdPartyLicenses`):
- ✅ **Boleh untuk game Roblox komersial**: Semua jalan, jembatan, trotoar, dan hasil *bake* yang kamu buat memakai Roader adalah **100% milikmu** dan bebas dipakai di game Roblox berbayar / bermonetisasi.
- ✅ **Boleh edit & modifikasi**: Kamu bebas mengunduh source code dari GitHub, mempelajari, memodifikasi, dan meng-upgrade Roader untuk pemakaian pribadi maupun tim.
- ❌ **Tidak boleh dijual ulang**: Fitur & modifikasi orisinal Roader tidak boleh dijual ulang, dikemas ulang sebagai plugin berbayar, atau di-reupload ke Roblox Creator Store / marketplace lain tanpa izin tertulis dari pembuat.
- 📜 **Lisensi Open-Source Asli Tetap Utuh**: Seluruh bagian yang berasal dari `stravant/roblox-roadhelper` serta paket pihak ketiga (`DraggerFramework`, `React-Lua`, `GoodSignal`, `Promise`, `Roact`) tetap berada di bawah lisensi MIT / Apache 2.0 aslinya.

---

## Support Pengembangan Roader *(Opsional)*
Roader dibagikan **gratis** agar semua developer Roblox bisa membangun map dan jembatan dengan cepat. Jika plugin ini membantu proyekmu dan kamu ingin mendukung pengembangan fitur selanjutnya:
- **Global (USD / EUR / PayPal / Card):** *(isi link Ko-fi kamu di sini)*
- **Indonesia (IDR / QRIS / E-Wallet):** *(isi link Mayar / Trakteer / Saweria kamu di sini)*
- **Roblox (Tip 50 Robux):** *(isi link Gamepass / Donation Place Roblox kamu di sini)*
