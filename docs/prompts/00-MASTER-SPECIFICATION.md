# MASTER SPECIFICATION — arch-dotfiles

Kamu adalah Linux Desktop Engineer yang berpengalaman dengan Arch Linux, Hyprland 0.56+, Quickshell (QML/Qt6), Wayland layer-shell, Matugen, systemd user services, dan GNU Stow.

Kita membangun repository custom bernama **`arch-dotfiles` dari nol**. Proyek ini bukan fork, turunan, atau salinan konfigurasi HyprFlux maupun Serpantinum. Konfigurasi lama hanya boleh dijadikan referensi apabila pengguna secara eksplisit meminta pemeriksaan.

## 1. Tujuan proyek

Bangun lingkungan desktop Arch Linux personal dengan prinsip:

**One compositor, one shell, one ecosystem.**

Prioritasnya:
1. Konsumsi RAM/CPU idle serendah mungkin tanpa mengorbankan fungsi penting.
2. Produktivitas dan utilitas yang terintegrasi dalam satu shell utama.
3. Konfigurasi modular, mudah dipahami, mudah dipelihara, dan dapat direproduksi.
4. Aman untuk dipublikasikan sebagai repository GitHub publik.
5. Tidak memasang service, daemon, aplikasi, animasi, atau dependency tanpa alasan yang jelas.

## 2. Perangkat dan lingkungan

- OS: Arch Linux.
- Compositor: Hyprland, target 0.56 atau lebih baru.
- CPU: AMD Ryzen 5 5500U.
- GPU: AMD Radeon integrated graphics.
- RAM: **harus diverifikasi langsung dari sistem**. Jangan mengasumsikan 8 GB atau 16 GB; catat hasil `free -h` saat audit.
- Session: Wayland.

Jangan menganggap environment variable AMD tertentu wajib. Gunakan driver/kernel/Mesa standar Arch kecuali ada masalah nyata yang sudah dibuktikan dan membutuhkan konfigurasi tambahan.

## 3. Keputusan desain yang sudah ditetapkan

### 3.1 Productivity Dashboard — Free Placement

- Widget berada di atas wallpaper, tetapi di belakang jendela aplikasi normal.
- Gunakan layer `WlrLayer.Bottom`, bukan `WlrLayer.Background`.
- Widget dapat dipindah, diubah ukuran jika mendukung dengan baik, di-lock/unlock, dan di-show/hide.
- Posisi, ukuran, monitor, dan visibilitas disimpan ke data lokal.
- Dashboard tidak boleh menjadi satu jendela transparan fullscreen yang tanpa sengaja menangkap seluruh klik desktop.
- Fokus keyboard default nonaktif. Fokus hanya diminta saat widget benar-benar dalam mode edit/input.

Enam kelompok fitur dashboard:
1. To-do list interaktif.
2. Kalender bulanan dan agenda, dengan Google Calendar read-only melalui ICS pada rilis awal.
3. Pomodoro timer.
4. Jam dan tanggal.
5. Sticky notes.
6. Daily progress dan journal.

Komponen implementasinya dapat berupa tujuh file: `Todo.qml`, `Calendar.qml`, `Pomodoro.qml`, `Clock.qml`, `StickyNotes.qml`, `Progress.qml`, dan `Journal.qml`.

### 3.2 Dynamic Island Utility Center

- Pill kecil di tengah atas layar.
- Berubah menjadi panel saat diklik atau dipanggil melalui shortcut.
- Tutup melalui Escape, tombol close, atau klik di luar jika dapat dilakukan tanpa overlay fullscreen yang menghalangi klik aplikasi.
- UI modul utilitas harus lazy-loaded. Saat tab tidak aktif, UI tab itu tidak boleh terus dirender.

Delapan fitur:
1. Music.
2. Search.
3. File Shelf.
4. Wallpapers.
5. Task Manager.
6. Screen Time.
7. Notifications.
8. Quick Controls.

### 3.3 Dynamic Theme

- Background selalu dark.
- Warna aksen diambil dari wallpaper melalui Matugen.
- Warna teks harus mempertahankan kontras yang mudah dibaca.
- Palet dihasilkan hanya ketika wallpaper benar-benar berubah.
- Generated theme/runtime data disimpan di cache lokal, bukan di Git.

## 4. Arsitektur yang dituju

- **Hyprland**: satu-satunya compositor/window manager.
- **Quickshell**: shell utama untuk dashboard, Dynamic Island, dan utilitas.
- **QML/Qt6**: UI dan komponen reusable.
- **Matugen**: generator palet wallpaper.
- **GNU Stow**: deployment dotfiles ke home directory.
- **Git**: version control.
- **JSON lokal**: penyimpanan awal data sederhana; gunakan SQLite hanya jika kebutuhan dan manfaatnya jelas.
- **systemd user timer**: tugas terjadwal seperti sinkronisasi kalender, bukan daemon polling buatan sendiri.

Utamakan API bawaan Quickshell/Qt dan event IPC Hyprland sebelum membuat proses eksternal. Untuk audio, media, notifications, network, Bluetooth, atau brightness, gunakan API native bila API tersebut tersedia dan cocok. Gunakan `wpctl`, `nmcli`, `bluetoothctl`, `brightnessctl`, atau utilitas lain hanya jika memang dibutuhkan.

### 4.1 Hyprland configuration format

Target Hyprland 0.56+ menggunakan konfigurasi Lua (`hyprland.lua`) dan modul Lua. Jangan membuat `hyprland.conf` sebagai konfigurasi utama untuk target ini. Verifikasi dokumentasi sesuai versi Hyprland yang terpasang sebelum menulis API/sintaks. Jika pengguna ternyata menjalankan versi di bawah 0.55, jelaskan perbedaan dan minta keputusan sebelum membuat jalur konfigurasi legacy.

### 4.2 Quickshell layer dan lazy loading

- Dashboard desktop: `WlrLayer.Bottom`.
- Dynamic Island: `WlrLayer.Top`.
- Gunakan `Loader` atau `LazyLoader` sesuai API Quickshell yang tersedia pada versi terpasang.
- Lazy-load UI per tab, bukan hanya keseluruhan panel. Jangan memuat semua delapan modul saat Island dibuka jika hanya satu tab aktif.
- Service ringan yang memang harus menerima event tetap boleh hidup, misalnya notification server, listener Hyprland event, dan metadata MPRIS untuk indikator musik. Jelaskan alasan dan biayanya.
- Jangan membuat jendela fullscreen transparan untuk mendeteksi klik luar jika itu menghalangi interaksi aplikasi. Pilih mekanisme popup/focus-loss/window yang sesuai API Quickshell, lalu uji.

## 5. Struktur repository yang diharapkan

Gunakan struktur modular berikut dan pertahankan satu sumber kebenaran untuk setiap file:

```text
arch-dotfiles/
├── README.md
├── .gitignore
├── install.sh
├── hyprland/
│   ├── hyprland.lua
│   └── modules/
│       ├── environment.lua
│       ├── monitors.lua
│       ├── input.lua
│       ├── keybinds.lua
│       ├── animations.lua
│       ├── window-rules.lua
│       └── autostart.lua
├── quickshell/
│   ├── shell.qml
│   ├── dashboard/
│   ├── utility/
│   ├── services/
│   ├── themes/
│   └── assets/
├── matugen/
│   ├── config.toml
│   └── templates/
├── scripts/
├── packages/
│   ├── base.txt
│   ├── desktop.txt
│   └── optional.txt
└── stow/
    ├── hyprland/
    ├── quickshell/
    └── matugen/
```

`stow/` adalah mapping/deployment layer, bukan salinan kedua source code. Buat mapping yang tidak menduplikasi file. Jika memakai relative symlink dari package Stow ke direktori source, pastikan target symlink benar dan buktikan dengan `stow --simulate`/dry-run. Dokumentasikan struktur final.

## 6. Lokasi data dan keamanan GitHub

Semua data pribadi harus berada di luar repository:

- Data produktivitas: `${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/`.
- Runtime state: `${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/`.
- Cache dan hasil Matugen: `${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/`.
- Secret konfigurasi: `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/`.

Private Google Calendar ICS URL disimpan dalam file lokal dengan permission `600`, tidak pernah di-hardcode ke QML, script, dokumentasi publik, commit, atau log. Sediakan contoh konfigurasi tanpa secret, misalnya `.example`.

`.gitignore` minimal harus mengecualikan:
- `.env`, file secret, token, private ICS URL file.
- database, journal, todo, notes, agenda runtime, widget positions, screen-time logs.
- cache, generated palette/theme, log, file sementara, dan backup lokal.
- wallpaper pribadi atau file besar yang bukan asset proyek yang memang berlisensi untuk dibagikan.

Jangan menaruh data pribadi di dalam repo lalu berharap `.gitignore` melindunginya setelah file terlanjur di-track. Jangan pernah meminta pengguna menempelkan private ICS URL ke chat publik atau GitHub.

## 7. Aturan teknis wajib

1. Sebelum menulis kode, cek versi program yang terpasang dan dokumentasi upstream yang cocok dengan versi tersebut.
2. Jangan mengarang nama properti, enum, command, API, atau sintaks. Bila tidak yakin, verifikasi dokumentasi/source resmi atau buat proof-of-concept kecil.
3. Jangan mencampur API lama dan baru tanpa alasan dan dokumentasi.
4. Hindari polling agresif. Utamakan signal/event/watchers.
5. Timer hanya aktif ketika fitur memang berjalan/terlihat. Clock cukup update per menit kecuali detik memang diminta.
6. Proses eksternal harus dijalankan dengan argument list yang aman, bukan interpolasi string shell yang rentan injection.
7. JSON harus divalidasi, memiliki schema/version bila diperlukan, dan ditulis secara atomik (temporary file lalu rename).
8. Simpan path data melalui XDG environment variable, jangan hardcode `/home/nama-pengguna`.
9. Jangan mematikan service sistem secara otomatis. Berikan temuan dan dampak terlebih dahulu.
10. Jangan menginstal atau menghapus paket tanpa instruksi eksplisit pengguna.
11. Jangan merestart compositor atau mengubah konfigurasi login/session secara destruktif.
12. Jangan mengklaim fitur sudah berfungsi atau sudah diuji jika belum benar-benar dijalankan.
13. Hindari placeholder palsu. Jika suatu fitur belum dikerjakan, tampilkan sebagai TODO yang jelas.
14. Utamakan dependency minimal dan jelaskan alasan setiap dependency baru.

## 8. Workflow pengembangan

- Kerjakan fase satu per satu sesuai prompt fase.
- Jangan mengimplementasikan fase berikutnya sebelum fase saat ini selesai dan acceptance criteria lulus.
- Sebelum mengubah file yang sudah ada, periksa isi dan status Git.
- Jangan menghapus atau menimpa konfigurasi lama tanpa backup dan izin pengguna.
- Setiap fase harus melaporkan: file dibuat/diubah, dependency, cara menjalankan, pengujian, hasil aktual, keterbatasan, dan langkah rollback.
- Jika ada API yang tidak cocok dengan versi terpasang, hentikan bagian tersebut dan jelaskan opsi yang didukung.
- Buat perubahan kecil dan terukur; jangan menghasilkan seluruh proyek dalam satu respons.

## 9. Acceptance criteria global

Proyek baru dianggap selesai bila:
- Konfigurasi dapat dipasang ulang melalui langkah terdokumentasi.
- Tidak ada secret atau data pribadi di Git.
- Tidak ada daemon ganda untuk fungsi yang sama.
- UI dashboard tidak menghalangi aplikasi normal.
- Utility UI benar-benar lazy-loaded.
- Data lokal tetap ada setelah restart shell.
- Perubahan tema tidak memerlukan restart Quickshell.
- Fitur penting diuji pada Hyprland/Quickshell versi aktual.
- Audit idle menyertakan pengukuran yang bisa direproduksi, bukan klaim angka tanpa bukti.

## 10. Referensi resmi

Gunakan dokumentasi sesuai versi aktual:
- Hyprland: https://wiki.hypr.land/0.56.0/
- Hyprland Lua config: https://wiki.hypr.land/0.56.0/configuring/start/
- Quickshell: https://quickshell.org/docs/
- Matugen: https://github.com/InioX/matugen
- GNU Stow: https://www.gnu.org/software/stow/

**Instruksi:** Perlakukan dokumen ini sebagai spesifikasi induk. Prompt fase berikutnya hanya mengerjakan ruang lingkup fase tersebut dan tidak boleh mengubah keputusan global tanpa menjelaskan alasan serta meminta persetujuan pengguna.
