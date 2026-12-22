# PHASE 4 — PRODUCTIVITY DASHBOARD

Baca Master Specification dan pastikan Phase 3 lulus. Kerjakan **dashboard produktivitas saja**. Jangan implementasikan Utility Center Phase 5.

## Tujuan

Implementasikan enam kelompok fitur produktivitas di `quickshell/dashboard/`, seluruh widget memakai `WidgetContainer.qml` dari Phase 3:

1. To-do list.
2. Calendar + agenda.
3. Pomodoro.
4. Clock/date.
5. Sticky notes.
6. Daily progress + journal.

Komponen yang boleh dibuat: `Clock.qml`, `Todo.qml`, `Progress.qml`, `StickyNotes.qml`, `Pomodoro.qml`, `Journal.qml`, `Calendar.qml`, serta service/storage yang dibutuhkan.

## 1. Storage dan data schema

Semua data disimpan lokal, di luar repository:

`${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/`

Contoh:
- `todo.json`
- `notes.json`
- `agenda.json`
- `journal/YYYY-MM-DD.json`
- `widgets.json` (dikelola oleh core, jangan diduplikasi)

Aturan:
- Buat schema JSON yang konsisten dan beri `schemaVersion`.
- Validasi isi saat load.
- Atomic write (temporary file lalu rename).
- Jika file rusak, jangan timpa diam-diam; pertahankan salinan dan tampilkan error/fallback yang aman.
- Simpan data secara lokal; jangan sinkronkan journal/todo/notes ke cloud.

## 2. Clock.qml

- Jam dan tanggal minimalis.
- Update setiap 60 detik secara default.
- Update per detik hanya bila pengguna memilih tampilan detik.
- Hindari animasi berat.

## 3. Todo.qml

- Tambah tugas.
- Centang/ubah status selesai.
- Edit dan hapus tugas.
- Simpan otomatis ke `todo.json`.
- Sediakan empty state yang rapi.
- Input harus dapat diketik tanpa mengambil fokus global secara permanen.
- Pertimbangkan tanggal tugas dan reset/progres harian dengan definisi yang konsisten.

## 4. Progress.qml

- Hitung progres harian berdasarkan rasio tugas selesai terhadap total tugas yang relevan pada hari itu.
- Jika tidak ada tugas, tampilkan empty state/0% dengan benar; jangan terjadi pembagian nol.
- Definisikan bagaimana tugas tanpa due date diperlakukan.
- Jangan membuat salinan data todo; baca dari StorageService/source of truth yang sama.

## 5. StickyNotes.qml

- Buat, edit, dan hapus catatan.
- Autosave dengan debounce pendek agar tidak menulis file pada setiap keystroke.
- Posisi/ukuran widget ditangani WidgetContainer; posisi catatan internal hanya disimpan jika memang diperlukan.
- Sediakan empty state.

## 6. Pomodoro.qml

- Mode focus dan break.
- Start, Pause, Resume, Reset.
- Durasi dapat dikonfigurasi dengan default yang wajar (misalnya 25/5 menit).
- Hitung berdasarkan deadline/monotonic time agar tidak drift karena timer UI terlambat.
- Timer hanya aktif saat sesi berjalan.
- Saat selesai, kirim notifikasi melalui notification path yang akan disediakan Quickshell; `notify-send` boleh menjadi fallback jika teruji dan tidak menimbulkan daemon ganda.
- Pastikan sesi tetap konsisten ketika widget ditutup atau shell reload; jelaskan apakah state sesi disimpan.

## 7. Journal.qml

- Satu entri per tanggal atau model multi-entry yang terdokumentasi.
- Simpan refleksi/aktivitas lokal.
- Autosave secara aman.
- Empty state dan tanggal yang jelas.
- Jangan pernah menulis isi jurnal ke log.

## 8. Calendar.qml dan Google Calendar read-only

- Kalender bulanan dan daftar agenda untuk tanggal terpilih/hari ini.
- Google Calendar sinkronisasi read-only melalui private iCal/ICS URL.
- Buat `scripts/sync-gcal.py`.
- Private ICS URL dibaca dari file lokal di `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url`, permission `600`. Jangan masukkan URL ke Git, QML, log, screenshot, atau dokumentasi publik.
- Buat contoh konfigurasi tanpa URL asli.
- Sinkronisasi terjadwal dengan systemd user service + timer, default interval konservatif (misalnya 60 menit). Hindari polling agresif.
- Gunakan conditional HTTP request (`ETag`/`If-Modified-Since`) jika server mendukung.
- Tangani offline, timeout, HTTP error, response kosong/0 byte, ICS tidak valid, dan response tanpa event.
- Jika gagal, pertahankan cache valid sebelumnya; jangan menimpa `agenda.json` dengan data kosong hanya karena request gagal.
- Tangani timezone, all-day event, event berulang, dan rentang waktu yang relevan. Pilih parser Python yang terawat dan dokumentasikan dependency-nya.
- Tulis output atomik.
- Bedakan “tidak ada agenda” dari “gagal sinkronisasi”.

## 9. Focus dan interaksi widget

- Dashboard normal tidak mengambil keyboard focus.
- Widget hanya menjadi focusable saat pengguna memulai input/edit.
- Setelah selesai/cancel, lepaskan fokus agar window tiling kembali menerima input.
- Gunakan API Quickshell sesuai versi aktual.

## Acceptance criteria Phase 4

1. Ketujuh komponen berjalan dan dibungkus WidgetContainer.
2. Todo/notes/journal bertahan setelah restart Quickshell.
3. Progress sesuai data todo dan menangani empty state.
4. Pomodoro start/pause/resume/reset dan notifikasi teruji.
5. Kalender menampilkan data cache dan membedakan offline vs agenda kosong.
6. ICS kosong atau gagal tidak merusak cache sebelumnya.
7. systemd user timer tidak berjalan lebih sering dari interval yang dipilih.
8. Tidak ada private URL/data pribadi di repository atau log.
9. Tidak ada timer yang berjalan saat fitur tidak membutuhkannya.

Laporkan schema data, dependency Python, file service/timer, cara menguji mode offline dan response kosong, hasil uji aktual, serta rollback. Jangan lanjut ke Phase 5.
