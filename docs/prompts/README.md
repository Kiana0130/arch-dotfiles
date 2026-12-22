# arch-dotfiles — Prompt Pack

Kumpulan prompt terpisah untuk merancang dan membangun custom Arch Linux desktop `arch-dotfiles`.

## Urutan penggunaan

1. Baca/kirim `prompts/00-MASTER-SPECIFICATION.md` terlebih dahulu sebagai konteks induk.
2. Jalankan satu prompt fase pada satu waktu, mulai dari `01-PHASE-2-FOUNDATION.md`.
3. Pastikan acceptance criteria fase tersebut lulus sebelum menjalankan fase berikutnya.
4. Saat berpindah chat atau AI, sertakan Master Specification, fase yang sedang dikerjakan, dan ringkasan status repository terbaru.

## File

- `00-MASTER-SPECIFICATION.md` — visi, arsitektur, aturan teknis, privasi, dan workflow.
- `01-PHASE-2-FOUNDATION.md` — struktur repository, Hyprland Lua, paket, Stow, instalasi aman.
- `02-PHASE-3-QUICKSHELL-CORE.md` — shell utama, Theme singleton, widget container, Dynamic Island.
- `03-PHASE-4-PRODUCTIVITY-DASHBOARD.md` — enam kelompok fitur produktivitas dan sinkronisasi kalender.
- `04-PHASE-5-UTILITY-CENTER.md` — delapan utilitas dalam Dynamic Island.
- `05-PHASE-6-DYNAMIC-THEME.md` — Matugen, wallpaper pipeline, pembaruan warna runtime.
- `06-PHASE-7-PERFORMANCE-AUDIT.md` — audit performa, pengukuran RAM, dan optimasi.

## Catatan sebelum dipublikasikan ke GitHub

Prompt ini aman dipublikasikan sebagai spesifikasi umum. Jangan ikut mengunggah data runtime, private Google Calendar ICS URL, token, database pribadi, jurnal, todo, catatan, cache, atau wallpaper pribadi. Simpan kredensial di luar repository.

RAM laptop harus diverifikasi dari sistem aktual (`free -h`). Jangan mengunci spesifikasi menjadi 8 GB atau 16 GB berdasarkan asumsi lama.

## Dokumentasi rujukan

- Hyprland 0.56: https://wiki.hypr.land/0.56.0/
- Hyprland Lua configuration: https://wiki.hypr.land/0.56.0/configuring/start/
- Quickshell documentation: https://quickshell.org/docs/
- Quickshell WlrLayershell: https://quickshell.org/docs/v0.3.2/types/Quickshell.Wayland/WlrLayershell/
- Quickshell LazyLoader: https://quickshell.org/docs/v0.3.2/types/Quickshell/LazyLoader/
- Matugen: https://github.com/InioX/matugen
- Matugen configuration: https://github.com/InioX/matugen/wiki/Configuration
- GNU Stow: https://www.gnu.org/software/stow/
