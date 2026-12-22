# PHASE 7 — PERFORMANCE AUDIT & FINALIZATION

Baca Master Specification dan audit implementasi Phase 2–6 yang sudah ada. Fase ini adalah audit dan perbaikan terukur, bukan alasan untuk menulis ulang seluruh proyek atau mematikan service secara massal.

## 1. Baseline dan metode ukur

Lakukan pengukuran sebelum/sesudah dengan kondisi yang sebanding:
- Session Wayland/Hyprland yang sama.
- Tidak ada browser/editor/game tambahan yang berjalan.
- Tunggu startup settle pada durasi yang sama.
- Catat jumlah monitor dan resolusi.
- Catat versi Hyprland, Quickshell, Qt, kernel, dan driver.
- Catat waktu setelah login dan apakah wallpaper/dashboard/Island dalam keadaan yang sama.

Perintah baseline ringkas:

```bash
free -h; ps -eo pid,comm,rss,%mem --sort=-rss | head -n 20; command -v smem >/dev/null && smem -tk
```

Gunakan `MemAvailable` sebagai indikator memori yang masih tersedia. Jangan menyamakan seluruh `used` dengan RAM aplikasi; Linux menggunakan page cache. Jika `smem` tersedia, gunakan PSS untuk mengurangi salah tafsir shared memory. Jika belum ada, jangan memasangnya tanpa persetujuan; catat bahwa pengukuran PSS belum tersedia.

## 2. Audit source code

Periksa semua QML, Lua, Python, shell script, systemd service/timer, dan config:
- Timer yang tetap aktif saat UI tertutup.
- Polling yang seharusnya event-driven.
- Polling Task Manager yang tidak berhenti setelah tab ditutup.
- Jam yang update terlalu sering.
- Calendar sync yang terlalu agresif.
- File watcher/connection yang bocor atau didaftarkan ganda.
- Model/listener yang tidak dibersihkan saat komponen di-unload.
- Proses subprocess yang tertinggal.
- JSON write yang terlalu sering atau tidak atomic.
- QML object yang terus aktif padahal tidak terlihat.

## 3. Audit service dan daemon

Identifikasi duplikasi:
- Notification server: Quickshell vs mako/dunst/swaync.
- Wallpaper backend: hanya satu dari hyprpaper/swww/awww.
- Bar/dock: tidak ada bar/dock tambahan jika fitur sudah ditangani shell.
- Audio: PipeWire/WirePlumber yang diperlukan, bukan beberapa audio stack.
- Network/Bluetooth: jangan jalankan manager duplikat.
- Tidak ada Quickshell instance ganda.

Jangan mematikan service secara otomatis. Untuk setiap rekomendasi, jelaskan fungsi, dampak, risiko, cara memeriksa, perintah manual, dan cara mengaktifkan kembali.

## 4. Audit dependency dan startup

- Catat dependency wajib vs opsional.
- Tunjukkan apakah paket dari official repository atau AUR.
- Periksa autostart Hyprland dan systemd user units agar tidak menjalankan komponen yang sama dua kali.
- Periksa startup time jika alat resmi tersedia.
- Jangan menghapus paket atau mengubah service tanpa persetujuan pengguna.

## 5. Functional regression test

Jalankan tes untuk:
- Dashboard tampil di Bottom layer dan tidak menutupi aplikasi.
- Widget drag/lock/show/hide dan restore position.
- Island expand/collapse, Escape, click outside.
- Lazy loading tab utility.
- Todo, progress, notes, journal persistence.
- Pomodoro lifecycle dan notification.
- Calendar cache/offline/ICS empty.
- Music MPRIS dan indikator pill.
- Search dan FileShelf.
- Wallpaper change serta Matugen regeneration.
- Task Manager start/stop polling.
- Screen Time event tracking.
- Notification history.
- Quick Controls.
- Theme fallback dan live update.

Gunakan validator/linter resmi yang tersedia sesuai versi, seperti Lua/QML/Python shell checks. Jangan mengarang command validator. Catat tes yang tidak bisa dilakukan dan alasannya.

## 6. Optimasi

Prioritaskan perbaikan dengan dampak terukur:
1. Hapus polling yang tidak perlu.
2. Unload UI dan model saat tab ditutup.
3. Kurangi frekuensi update yang tidak terlihat.
4. Gunakan event/signal.
5. Hindari thumbnail gambar resolusi penuh.
6. Batasi history/cache.
7. Hapus proses duplikat setelah konfirmasi.

Jangan mengejar angka idle tertentu dengan mematikan fungsi penting. Tidak ada janji target RAM sebelum hasil ukur nyata tersedia.

## 7. Dokumentasi dan finalisasi

Perbarui README dengan:
- Fitur dan screenshot yang tidak mengandung data pribadi.
- Daftar dependency dan alasan.
- Instalasi/dry-run/rollback.
- Struktur data lokal dan backup/restore.
- Konfigurasi ICS secara privat tanpa contoh secret asli.
- Pemilihan wallpaper backend.
- Troubleshooting.
- Cara update dan uninstall.
- Hasil benchmark sebelum/sesudah beserta kondisi pengukuran.

Periksa Git status dan pastikan tidak ada data pribadi, URL ICS privat, token, cache, journal, atau database yang ikut ter-track.

## Acceptance criteria Phase 7

1. Hasil baseline dan sesudah dapat dibandingkan secara adil.
2. Ada tabel proses dengan RSS/PSS jika tersedia.
3. Semua timer/polling yang tidak diperlukan diperbaiki atau diberi alasan.
4. Tidak ada daemon duplikat yang tidak disengaja.
5. Functional regression test dilaporkan dengan status pass/fail/not tested.
6. Tidak ada perubahan destruktif tanpa persetujuan.
7. README dan prosedur rollback lengkap.
8. Git repository bersih dari secret dan data pribadi.

Akhiri dengan laporan final yang membedakan fakta pengukuran, estimasi, dan rekomendasi. Jangan mengklaim sistem ringan hanya dari satu angka `free -h`.
