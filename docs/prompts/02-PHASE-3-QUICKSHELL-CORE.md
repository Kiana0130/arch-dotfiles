# PHASE 3 — QUICKSHELL CORE

Baca `00-MASTER-SPECIFICATION.md` dan pastikan Phase 2 sudah selesai. Kerjakan **Phase 3 saja**. Jangan implementasikan seluruh widget produktivitas atau delapan utility; cukup siapkan core dan stub yang benar-benar diperlukan.

## Tujuan

Bangun kerangka Quickshell yang stabil dan modular:
- `quickshell/shell.qml`
- `quickshell/themes/Theme.qml`
- `quickshell/themes/qmldir` bila diperlukan untuk singleton registration
- `quickshell/dashboard/WidgetContainer.qml`
- `quickshell/utility/Island.qml`
- service minimal untuk state/layout dan IPC bila memang diperlukan.

Sebelum menulis QML, deteksi versi Quickshell dan Qt6 yang terpasang. Baca dokumentasi resmi yang cocok dengan versi itu. Jangan berasumsi API dari contoh lama masih berlaku.

## 1. Shell entry point

- Buat `shell.qml` sebagai root Quickshell.
- Pisahkan window desktop layer dan Island menjadi komponen modular.
- Pastikan seluruh file import dan module path dapat di-resolve.
- Hindari autostart proses yang belum diperlukan.
- Jangan membuat timer global yang terus berjalan tanpa fungsi.

## 2. Theme singleton

Buat `Theme.qml` sebagai singleton dengan:
- Palet dasar dark minimalist sebagai fallback.
- Properti warna background, surface, text, muted, border, accent, accentContainer, success, warning, danger.
- Kontras teks yang terjaga.
- Kemampuan membaca file tema hasil Matugen dari cache lokal ketika file tersedia.
- Perubahan warna reaktif saat file tema berubah, tanpa restart Quickshell.

Jangan mengedit file source `Theme.qml` setiap kali Matugen berjalan. Pisahkan source code dan generated runtime theme. Gunakan mekanisme file watcher/FileView/adapter yang memang didukung versi Quickshell terpasang; verifikasi API-nya.

## 3. Dashboard desktop layer

Buat dashboard dengan layer `WlrLayer.Bottom`, yaitu di atas wallpaper dan di bawah window normal. Jangan gunakan `WlrLayer.Background` untuk widget interaktif.

Desain implementasi harus mempertimbangkan:
- Widget bebas posisi.
- Widget berada di desktop layer, bukan di atas aplikasi.
- Klik pada widget tetap berfungsi.
- Area kosong desktop tidak menjadi jendela fullscreen yang menyerap seluruh input.
- Setiap widget memiliki ukuran dan posisi sendiri.
- Multi-monitor aman.

Jika pilihan teknis terbaik adalah satu layer surface per widget atau pendekatan lain, jelaskan alasan dan uji konsekuensi input/layer-nya. Jangan memilih pendekatan yang membuat seluruh desktop tidak bisa diklik.

## 4. WidgetContainer.qml

Buat komponen reusable untuk widget yang mendukung:
- Drag untuk memindahkan widget saat edit mode.
- Resize jika interaksi resize dapat dibuat stabil dan intuitif.
- Lock/unlock mode.
- Toggle show/hide per widget dan global.
- Posisi dan ukuran tersimpan di JSON lokal.
- Identitas monitor, koordinat, ukuran, visible, dan versi schema tersimpan.
- Posisi dipulihkan setelah shell restart.
- Jika monitor sebelumnya tidak tersedia, fallback ke monitor aktif/utama dan clamp posisi agar widget tetap terlihat.
- Tulis JSON secara atomik dan validasi sebelum digunakan.

Lokasi data: `${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/widgets.json`. Jangan menyimpan data layout pengguna di repository.

## 5. Keyboard focus

- Default dashboard tidak mengambil keyboard focus.
- Saat pengguna mengaktifkan editor Todo/Notes/Journal pada fase berikutnya, focus hanya diminta selama mode input.
- Gunakan API focus Quickshell yang sesuai versi, misalnya properti focusable/keyboard-focus yang benar untuk jenis window yang digunakan.
- Jangan memaksa semua dashboard window selalu fokus.

## 6. Dynamic Island

Buat `Island.qml`:
- Panel kecil di posisi top-center pada layer `WlrLayer.Top`.
- Default collapsed berupa pill ringkas.
- Dapat expand melalui klik dan exposed function/IPC untuk shortcut Hyprland.
- Escape menutup panel.
- Klik di luar menutup panel jika mekanismenya tidak memerlukan fullscreen input-catcher yang mengganggu klik aplikasi.
- Saat collapsed, utility content tidak dibuat.
- Saat expanded, hanya tab terpilih yang dimuat menggunakan `Loader` atau `LazyLoader` sesuai API versi aktual.
- Sediakan stub/tab placeholder untuk fase selanjutnya, bukan implementasi fitur yang belum dikerjakan.
- Pill boleh menampilkan indikator musik ringkas nantinya, tetapi jangan membuat service musik penuh pada fase ini.

Verifikasi cara IPC Quickshell yang benar dan buat fungsi publik yang dapat dipanggil oleh Hyprland keybind. Jangan mengarang command `qs ipc` atau nama target/function. Sertakan command uji yang benar-benar valid untuk versi terpasang.

## Acceptance criteria Phase 3

1. Quickshell dapat memuat `shell.qml` tanpa import error.
2. Dashboard muncul pada layer Bottom; jendela aplikasi biasa tetap berada di atas widget.
3. Widget dapat dipindah dan posisi tersimpan setelah restart.
4. Area kosong desktop tetap menerima interaksi normal.
5. Island tampil pada top-center, expand/collapse, dan Escape bekerja.
6. Saat Island tertutup, utility UI tidak dibuat; ketika dibuka hanya tab aktif yang dimuat.
7. Theme fallback terlihat walau file Matugen belum ada.
8. Tidak ada polling/timer yang tidak perlu.

Laporkan API Quickshell yang dipakai beserta versi dokumentasinya, file yang dibuat, hasil uji aktual, dan keterbatasan. Jangan lanjut ke Phase 4.
