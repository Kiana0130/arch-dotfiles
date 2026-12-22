# PHASE 2 — FOUNDATION

Baca dan patuhi `00-MASTER-SPECIFICATION.md` terlebih dahulu. Kerjakan **Phase 2 saja**. Jangan membuat implementasi Quickshell dashboard/utility pada fase ini.

## Tujuan

Siapkan fondasi repository `arch-dotfiles`: struktur direktori, konfigurasi dasar Hyprland Lua untuk target 0.56+, package manifests, `.gitignore`, README awal, pemetaan GNU Stow, dan installer yang aman.

## 1. Audit prasyarat tanpa mengubah sistem

Sebelum menulis konfigurasi:
- Deteksi versi Arch, Hyprland, Lua/runtime yang relevan, GNU Stow, dan shell yang digunakan.
- Catat RAM aktual menggunakan `free -h`; jangan mengasumsikan 8 GB atau 16 GB.
- Verifikasi apakah sesi berjalan di Wayland dan GPU menggunakan driver AMD yang sesuai.
- Jangan menginstal, menghapus, atau menonaktifkan apa pun.

## 2. Buat struktur repository

Buat struktur sesuai Master Specification, minimal:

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
│   ├── dashboard/
│   ├── utility/
│   ├── services/
│   ├── themes/
│   └── assets/
├── matugen/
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

Direktori yang belum digunakan boleh berisi `.gitkeep` atau README kecil. Jangan membuat kode fitur fase berikutnya.

## 3. Hyprland Lua configuration

- Target Hyprland 0.56+; gunakan `hyprland.lua` dan modul Lua, bukan `hyprland.conf` sebagai file utama.
- Verifikasi API Lua berdasarkan dokumentasi versi yang terpasang. Jangan menyalin contoh versi berbeda tanpa mengecek perubahan API.
- `hyprland.lua` harus menjadi entry point dan memuat modul dengan `require()` yang path-nya benar.
- `monitors.lua`: konfigurasi portable dengan mode `preferred`, posisi `auto`, dan scale `1`. Tangani monitor internal/eksternal secara aman; jangan hardcode nama monitor yang belum diketahui.
- `environment.lua`: pertahankan environment Wayland/Qt/GTK yang memang diperlukan. Jangan menambahkan variable AMD/WLR acak. Gunakan default Mesa/amdgpu kecuali bukti menunjukkan kebutuhan khusus.
- `animations.lua`: animasi minimal, cepat, dan tidak berlebihan. Matikan atau minimalkan blur/efek mahal.
- `keybinds.lua`: terminal, launcher placeholder, close window, workspace dasar, toggle dashboard, dan toggle Dynamic Island. Untuk dua toggle Quickshell, gunakan placeholder yang jelas atau command IPC Quickshell yang sudah diverifikasi; jangan membuat keybind yang memanggil command fiktif.
- `autostart.lua`: hanya proses esensial. Jangan jalankan bar, notification daemon, wallpaper daemon, atau shell lain yang akan digantikan Quickshell. Quickshell belum harus di-autostart pada fase ini kecuali kerangka launch yang aman sudah ada.

## 4. Package manifests

Buat `base.txt`, `desktop.txt`, dan `optional.txt`.

- `base.txt`: alat pengelolaan repository/konfigurasi yang benar-benar dibutuhkan.
- `desktop.txt`: komponen desktop yang akan dipakai pada fase berikutnya.
- `optional.txt`: alat opsional untuk debugging, monitoring, atau pengalaman tambahan.
- Verifikasi nama paket dan repository Arch/AUR. Tandai secara jelas paket official repo vs AUR.
- Jangan memasukkan banyak alternatif untuk fungsi yang sama. Pilih kandidat utama atau tandai alternatif sebagai opsional.
- Jangan memasukkan Quickshell API/tool yang belum diverifikasi ketersediaannya pada Arch.

## 5. GNU Stow mapping

Buat `stow/` sebagai deployment layer dan tetapkan satu sumber kebenaran untuk file konfigurasi. Jangan menggandakan source code di root dan di package Stow.

- Gunakan mapping/symlink relatif jika diperlukan agar `hyprland/`, `quickshell/`, dan `matugen/` tetap menjadi canonical source.
- Pastikan relative symlink tidak putus setelah repository dipindahkan.
- Buat command dry-run/simulasi Stow dan verifikasi hasilnya.
- Dokumentasikan command Stow yang digunakan.
- Jangan menjalankan stow ke home pengguna pada fase ini tanpa persetujuan eksplisit.

## 6. Data dan `.gitignore`

Buat `.gitignore` yang mencegah data runtime, secret, database, jurnal, todo, catatan, agenda, posisi widget, screen-time log, cache, generated theme, log, backup, dan file sementara masuk Git.

Jangan membuat file yang berisi private ICS URL. Buat hanya contoh tanpa secret bila diperlukan. Ingat: `.gitignore` tidak menghapus file yang sudah terlanjur di-track.

## 7. install.sh yang aman

Buat root `install.sh` dengan prinsip:
- Default hanya menampilkan pemeriksaan/dry-run; tidak mengubah home directory.
- Memeriksa GNU Stow dan struktur repository.
- Menunjukkan konflik terlebih dahulu.
- Menolak menimpa file/direktori yang sudah ada secara diam-diam.
- Backup hanya konfigurasi yang memang akan diganti, misalnya `~/.config/hypr`, bukan seluruh `~/.config`.
- Backup memakai timestamp dan disimpan di lokasi yang jelas.
- Sediakan mode eksplisit seperti `--dry-run`, `--backup-conflicts`, dan `--install` atau desain setara yang aman.
- Idempotent: menjalankan ulang tidak membuat symlink bertumpuk atau merusak konfigurasi.
- Jangan menggunakan `sudo` kecuali ada alasan yang benar-benar diperlukan.
- Jangan menggunakan `stow --adopt` atau overwrite otomatis.
- Sertakan cara rollback.

## Acceptance criteria Phase 2

1. Struktur direktori sesuai spesifikasi dan tidak ada source duplikat.
2. Hyprland Lua entry point dan modul valid secara sintaks berdasarkan versi aktual.
3. `hyprctl configerrors` atau mekanisme validasi resmi yang sesuai versi tidak menunjukkan error, bila dapat diuji tanpa mengganti session.
4. GNU Stow dry-run menunjukkan mapping yang benar dan tidak merusak file existing.
5. `.gitignore` melindungi semua data pribadi yang disepakati.
6. `install.sh` default tidak mengubah sistem/home.
7. README menjelaskan instalasi manual, dry-run, install, backup, dan rollback.

Akhiri dengan daftar file yang dibuat, package yang direkomendasikan, hasil tes aktual, hal yang belum dapat diuji, dan perintah untuk meninjau hasil. Jangan lanjut ke Phase 3.
