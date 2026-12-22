# PHASE 6 — DYNAMIC THEME

Baca Master Specification dan pastikan Quickshell Theme singleton dari Phase 3 tersedia. Implementasikan pipeline wallpaper-driven theme menggunakan Matugen. Jangan mengubah desain dashboard/Island kecuali diperlukan untuk integrasi warna.

## 1. Matugen configuration

Buat:
- `matugen/config.toml`
- `matugen/templates/` untuk output theme Quickshell dan Hyprland.

Sebelum menulis config, periksa versi Matugen yang terpasang dan dokumentasi/release yang sesuai. Sintaks template, JSON output, dan opsi CLI bisa berubah; jangan mengarang key config.

Target output runtime:
- JSON palet warna untuk Quickshell di `${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/theme/colors.json`.
- Output/command untuk warna Hyprland yang tidak menjadi source code utama dan tidak disimpan sebagai data pribadi.

Palet selalu memakai dark scheme, dengan aksen dari wallpaper. Sertakan warna surface, text, muted, border, accent, success, warning, dan danger dengan kontras yang layak.

## 2. set-wallpaper.sh

Buat `scripts/set-wallpaper.sh` dengan perilaku:
1. Menerima path gambar sebagai argumen.
2. Memvalidasi file ada, dapat dibaca, dan format didukung.
3. Mengganti wallpaper menggunakan **satu backend yang dipilih**. Jangan start beberapa wallpaper daemon.
4. Membandingkan wallpaper terpilih sebelumnya (path dan/atau hash konten) agar Matugen hanya dijalankan ketika gambar benar-benar berubah.
5. Menjalankan Matugen sekali untuk menghasilkan tema dark.
6. Menulis hasil generated secara atomik.
7. Memastikan Quickshell mendeteksi perubahan file tema secara otomatis; tidak perlu restart Quickshell.
8. Memperbarui warna Hyprland melalui mekanisme runtime yang didukung versi aktual. Jika diperlukan `hyprctl reload`, itu hanya reload konfigurasi dan bukan restart compositor; jelaskan alasannya. Prioritaskan perubahan runtime yang lebih ringan jika didukung.
9. Jika Matugen gagal, pertahankan tema valid sebelumnya dan tampilkan error yang membantu.
10. Jangan memasukkan gambar wallpaper atau hasil generated ke Git.

Backend awal yang disarankan adalah `hyprpaper` untuk static wallpaper sederhana. Jika pengguna memilih swww/awww atau kebutuhan memerlukan fitur lain, gunakan hanya satu backend dan jelaskan trade-off/dependency.

## 3. Theme.qml integration

- Theme singleton membaca JSON generated.
- Gunakan file watcher/FileView atau API watch yang benar untuk versi Quickshell.
- Perubahan properti harus reaktif ke semua widget dan Island.
- Saat file hilang/invalid, gunakan fallback dark palette tanpa crash.
- Jangan mengedit source QML ketika generator berjalan.
- Jangan memerlukan restart shell.

## 4. Hyprland integration

- Verifikasi cara mengubah warna border/decoration di Hyprland Lua/runtime berdasarkan versi aktual.
- Jangan membuat konfigurasi Lua yang tidak valid.
- Gunakan satu output palet sebagai source of truth; hindari nilai warna yang diduplikasi manual di banyak file.
- Hindari command `hyprctl` berulang; jalankan hanya saat theme berubah.

## Acceptance criteria Phase 6

1. `set-wallpaper.sh` menolak file invalid.
2. Mengganti wallpaper memperbarui wallpaper dan palet.
3. Memilih wallpaper yang sama tanpa perubahan konten tidak menjalankan Matugen ulang.
4. Quickshell memperbarui warna tanpa restart.
5. Hyprland memperbarui warna tanpa restart compositor.
6. Kegagalan Matugen tidak merusak generated theme terakhir yang valid.
7. Hanya satu wallpaper backend/daemon yang digunakan.
8. Generated file berada di cache/data lokal dan tidak masuk Git.

Laporkan versi Matugen, command aktual, template, lokasi output, cara menguji fallback, dan hasil pengujian. Jangan lanjut ke Phase 7.
