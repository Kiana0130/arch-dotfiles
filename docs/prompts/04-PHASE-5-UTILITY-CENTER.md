# PHASE 5 — UTILITY CENTER

Baca Master Specification dan pastikan Phase 3 (Island/core) serta Phase 4 (jika sudah dikerjakan) tidak mengalami regresi. Implementasikan **delapan utility** di `quickshell/utility/`. Jangan mengubah fondasi dashboard tanpa alasan yang dijelaskan.

Semua utility hanya diakses melalui Dynamic Island. UI tiap tab wajib lazy-loaded: tab yang tidak aktif tidak dibuat/dirender. Saat Island tertutup, seluruh utility UI tidak aktif. Service ringan yang perlu menerima event dapat tetap hidup dengan alasan yang terdokumentasi.

## 1. Music.qml

- Gunakan MPRIS melalui API Quickshell yang tersedia pada versi aktual jika cocok.
- Tampilkan judul/artis, play/pause, previous/next, dan status playback.
- Saat Island tertutup, pill boleh menunjukkan indikator/metadata ringkas bila musik berjalan.
- Metadata service harus ringan dan event-driven; jangan polling metadata terus-menerus.
- Tangani tidak ada player aktif dengan empty state.

## 2. Search.qml

- Pencarian aplikasi dari file `.desktop`.
- Pencarian file dilakukan hanya ketika pengguna mengetik/membuka tab; tidak boleh membuat indexing daemon/background database tanpa persetujuan.
- Batasi lokasi pencarian default ke direktori pengguna yang relevan.
- Debounce input dan batalkan pencarian sebelumnya ketika query berubah.
- Jalankan command dengan argument list, bukan shell interpolation.
- Tampilkan empty state dan hasil/error secara jelas.

## 3. FileShelf.qml

- Simpan referensi path file/folder untuk akses cepat.
- Jangan menyalin isi file ke database shelf; simpan path, label, tipe, dan timestamp yang diperlukan saja.
- Klik membuka file menggunakan mekanisme desktop yang aman.
- Tangani path yang sudah tidak ada.
- Simpan data ke `file-shelf.json` di data directory lokal.

## 4. Wallpapers.qml

- Galeri thumbnail ringan dari direktori wallpaper yang dikonfigurasi.
- Thumbnail cache boleh dibuat saat dibutuhkan dan disimpan di cache lokal.
- Pemilihan wallpaper harus melewati satu backend wallpaper saja.
- Default awal boleh menggunakan `hyprpaper` untuk kebutuhan static wallpaper; jika kebutuhan transisi tidak terpenuhi, jelaskan satu alternatif sebelum mengganti backend.
- Jangan menjalankan `swww`, `awww`, dan `hyprpaper` bersamaan.
- Jangan memuat semua gambar resolusi penuh ke memori sekaligus.
- Integrasikan dengan script `set-wallpaper.sh` yang akan dibuat pada Phase 6; jika belum tersedia, buat interface sementara yang jelas dan tidak berpura-pura selesai.

## 5. TaskManager.qml

- Menampilkan proses, CPU, RAM, dan aksi kill.
- Baca `/proc` hanya ketika tab Task Manager aktif/terbuka.
- Polling maksimal setiap 2 detik saat tab aktif, atau gunakan metode event-driven bila memungkinkan.
- Hitung penggunaan CPU dari delta counter yang benar, bukan satu sampel mentah.
- Jangan membuat subprocess `ps` setiap detik.
- SIGTERM menjadi aksi awal; SIGKILL memerlukan konfirmasi.
- Lindungi proses sistem/proses penting dan cegah kill PID yang sudah berubah (validasi PID/start time).
- Hentikan timer dan lepaskan model saat tab ditutup.

## 6. ScreenTime.qml

- Catat durasi penggunaan aplikasi harian dari event Hyprland IPC (`activewindow`/event relevan sesuai versi dan payload aktual).
- Gunakan listener/event stream Quickshell Hyprland API bila tersedia.
- Jangan polling `hyprctl activewindow` setiap detik.
- Simpan hanya app class/identifier dan durasi, bukan judul window atau teks sensitif.
- Tangani idle/lock/suspend, window tanpa class, pergantian workspace, dan shell restart.
- Simpan data lokal dengan rotasi harian/schema yang jelas.

## 7. Notifications.qml

- Gunakan satu notification server terpadu di Quickshell jika didukung versi yang digunakan.
- Jangan menjalankan mako, dunst, swaync, atau notification daemon lain secara bersamaan.
- Pertahankan action/reply/urgency/timeout yang didukung protokol.
- Implementasikan history lokal dengan opsi clear; tentukan batas jumlah item agar storage tidak tumbuh tanpa batas.
- Notification server harus tetap menerima notifikasi saat Island tertutup, sedangkan UI history lazy-loaded.
- Jangan simpan body notifikasi sensitif ke log.

## 8. QuickControls.qml

Kontrol:
- Volume/audio.
- Brightness.
- Wi-Fi.
- Bluetooth.

Prioritas:
1. API native Quickshell/Qt yang benar-benar tersedia dan sesuai versi.
2. Tool sistem yang sudah terpasang seperti `wpctl`, `brightnessctl`, `nmcli`, `bluetoothctl` sebagai fallback.

Jangan memasang dua pengelola untuk fungsi yang sama. Jangan melakukan polling status cepat; gunakan event/signal atau refresh hanya ketika panel dibuka dan setelah aksi.

## 9. Integrasi Island dan lazy loading

- Registrasikan delapan tab di Island.
- Saat Island collapsed, utility UI tidak diinstansiasi.
- Saat Island expanded, hanya tab terpilih aktif.
- Ketika berpindah tab, unload UI tab sebelumnya kecuali ada alasan UX kuat untuk mempertahankan state; state penting simpan di service/data, bukan hanya memori UI.
- Saat tab ditutup, timer/polling lokalnya harus berhenti.
- Escape dan klik luar harus tetap berfungsi.

## Acceptance criteria Phase 5

1. Delapan utility tersedia dari Island.
2. Utility UI tidak dimuat ketika Island tertutup.
3. Hanya tab aktif yang dirender.
4. Task Manager berhenti polling saat tab ditutup.
5. Screen Time menggunakan event IPC, bukan polling setiap detik.
6. Tidak ada notification daemon atau wallpaper daemon ganda.
7. Music pill tetap dapat menunjukkan status ringkas tanpa memuat UI Music penuh.
8. Quick Controls bekerja atau menyatakan dependency yang belum ada secara eksplisit.
9. FileShelf hanya menyimpan path/reference.
10. Semua proses eksternal memakai argumen aman dan ditangani jika command tidak tersedia.

Laporkan API native yang dipakai, fallback eksternal, dependency baru, resource yang tetap hidup saat Island tertutup, dan hasil pengujian. Jangan lanjut ke Phase 6.
