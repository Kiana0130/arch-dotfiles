# arch-dotfiles

**Cozy Retro Planner** — a custom, minimalist Arch Linux desktop built from scratch around one guiding principle:

> **One compositor, one shell, one ecosystem.**

Warm ivory stationery cards, walnut ink typography, a floating top rail, a lazy-loaded Dynamic Island Utility Center, multi-monitor wallpaper theming, and an integrated desktop productivity planner — engineered natively on **Hyprland (Lua)** and **Quickshell (Qt6/QML)** with zero duplicate desktop daemons and low idle resource usage.

[![Arch Linux](https://img.shields.io/badge/OS-Arch%20Linux-1793D1?style=flat-square&logo=archlinux&logoColor=white)](https://archlinux.org/)
[![Hyprland](https://img.shields.io/badge/Hyprland-0.57.0%20Lua-58E1FF?style=flat-square)](https://hyprland.org/)
[![Quickshell](https://img.shields.io/badge/Quickshell-0.3.2%20(Qt6%2FQML)-C88A4B?style=flat-square)](https://quickshell.outfoxxed.me/)
[![Matugen](https://img.shields.io/badge/Matugen-4.2.0-E2AE46?style=flat-square)](https://github.com/InioX/matugen)
[![awww](https://img.shields.io/badge/Wallpaper-awww%200.12.1-5C6B3C?style=flat-square)](https://codeberg.org/LGFae/awww)
[![GNU Stow](https://img.shields.io/badge/Deploy-GNU%20Stow-322011?style=flat-square)](https://www.gnu.org/software/stow/)

![Desktop Overview](docs/assets/screenshots/desktop-overview.png)

---

## Table of Contents

- [Screenshots](#screenshots)
- [Features](#features)
- [Requirements](#requirements)
- [Installation Guide](#installation-guide)
- [`install.sh` Usage Reference](#installsh-usage-reference)
- [User Guide](#user-guide)
- [Keyboard Shortcuts](#keyboard-shortcuts)
- [Customization](#customization)
- [Performance & Software Rendering](#performance--software-rendering)
- [Troubleshooting](#troubleshooting)
- [Uninstallation & Backup](#uninstallation--backup)
- [Project Structure](#project-structure)
- [License & Credits](#license--credits)

---

## Screenshots

### Desktop Overview
Cozy Retro Planner dashboard (`WlrLayer.Bottom`) paired with the per-monitor 48 px Floating Top Rail (`WlrLayer.Top`, `exclusiveZone: 48`) so application tabs stay unobstructed.

![Desktop Overview](docs/assets/screenshots/desktop-overview.png)

### Productivity Planner Widgets
Close-up of the Flip Clock, Circular Pomodoro, Open Book Daily Journal, Calendar & Agenda, Today's To-Do, Sticky Notes Cluster, and Daily Progress cards.

![Planner Widgets](docs/assets/screenshots/planner-widgets.png)

### Dynamic Island (Collapsed & Expanded)
Top-center capsule with a software-renderer-safe circular album artwork medallion (`Canvas`), expanding cleanly below the Top Rail into the Music Player (with real-time synced lyrics & 10-band EQ), Pin/Keep-Open mode, Clipboard, Settings, and Power Menu.

![Dynamic Island](docs/assets/screenshots/dynamic-island.png)

### Utility Center Modules
Eight strictly lazy-loaded utilities inside a single overlay (shown here: Music, Application Search, Task Manager with `/proc` sparklines, and Screen Time analytics).

![Utility Center](docs/assets/screenshots/utility-center.png)

### Widget Management, Resize Mode & Recovery
Persistent Resize Mode (`−` / `+` step buttons, `⤢` toggle, unclipped `22×22` corner grips) and safe widget visibility recovery via the Utility Center `Widgets` manager and `Settings` panel.

![Widget Management](docs/assets/screenshots/widget-management.png)

### Multi-Monitor Wallpapers & Dynamic Theme
Per-monitor wallpaper assignment (`eDP-1`, `DP-1`, or `All`) backed by `awww 0.12.1`, bundled 1920×1080 Cozy Retro wallpapers, and live Matugen `4.2.0` palette harmonization.

![Cozy Wallpapers](docs/assets/screenshots/cozy-wallpapers.png)

---

## Features

### Desktop Environment
- **Canonical Hyprland 0.57.0 Lua Configuration** — Modular setup under `hyprland/modules/` (`environment`, `monitors`, `input`, `animations`, `window-rules`, `keybinds`, `autostart`, `theme`).
- **Floating Top Rail** — Transparent 48 px per-monitor panel reserving an `exclusiveZone` of 48 px so maximized or tiled application tabs are never covered, featuring Workspace Indicator (left), Dynamic Island (center), and System Status + Clock & Date capsule (right).
- **Workspace Indicator (1–5)** — Event-driven Hyprland IPC capsule showing active, occupied, empty, and cross-monitor states with direct Lua mouse click (`hl.dsp.focus`) and scroll-wheel workspace cycling.
- **Dynamic Island** — Compact status/music pill with circular album artwork (and Cozy Retro vinyl fallback) that expands on click or IPC, supports a **Pin / Keep Open** mode (`󰐃 Pin`) so you can keep panels open while clicking/typing in other apps, and closes on `Escape` or outside click (`HyprlandFocusGrab`) when unpinned.
- **Volume, Brightness & Mic OSD** — Lightweight, click-through Cozy Retro bottom-center overlay (`Osd.qml`) on the focused monitor that appears automatically on audio/brightness/mic adjustments and auto-hides after 1.7 s with zero idle polling.
- **Focus-Follows-Mouse** — Tuned for consistent Arch/Hyprland pointer focus across tiled windows, floating windows, and dual monitors (`follow_mouse = 1`, `mouse_refocus = true`, `float_switch_override_focus = 2`, `focus_on_close = 0`, `misc.mouse_move_focuses_monitor = true`, `layers.layers_hog_keyboard_focus = false`).
- **Multi-Monitor Aware** — Independent Top Rail per screen, cursor-monitor Dynamic Island targeting, per-widget monitor switching (`⇄`), and independent wallpaper assignment for `DP-1` and `eDP-1`.

### Productivity Dashboard (`WlrLayer.Bottom`)
- **Flip Clock** — Split-flap mechanical clock with native `SystemClock`, minute precision by default (optional `:ss` seconds, `12H`/`24H`, and timezone persistence).
- **Circular Pomodoro** — Focus, Short Break, and Long Break modes with monotonic drift-free `ElapsedTimer`, session counter, cross-restart state persistence, and `notify-send` alerts (zero idle timer when stopped).
- **Sticky Notes Cluster** — Multi-note tilted paper cards backed by a stable `ListModel` (preserves input focus and cursor across multi-character typing), color tag cycling, and debounced 600 ms local autosave (`notes.json`).
- **Open Book Daily Journal** — Two-page ruled notebook spread with date navigation, mood picker, and per-day local JSON entries (`journal/YYYY-MM-DD.json`, never logged).
- **Today's To-Do** — Inline add, checkbox completion, inline edit, delete, and `Today`/`Any` due toggle stored atomically in `todo.json`.
- **Daily Progress** — Reactive completion indicator synced directly to `TodoStore` with zero polling.
- **Calendar & Agenda** — Monthly grid, date selector, and optional read-only Google Calendar ICS cache (`agenda.json`) that stays readable offline without ever logging private URLs.

### Widget Management
- **Smooth Drag & Move** — Full-width top header drag strip (plus card frame margins and full top leather edge on Journal) using frame-paced commits (`28 ms` cadence) to avoid Wayland margin feedback jitter or flicker.
- **Consistent Resize Controls & Resize Mode** — Toggle Resize Mode per widget (`⤢`), globally (`Super + Shift + D`), or from the Utility Center `Widgets` panel for persistent `−` / `+` step buttons and a `22×22` unclipped inside-corner drag grip.
- **Widget Visibility & Safe Hide** — Clicking `×` hides a widget without deleting any notes, tasks, journal entries, or saved geometry.
- **Widget Recovery** — Hidden widgets can be restored individually or all at once via the Utility Center `Widgets` manager, `Settings → Widgets`, or `quickshell ipc call dashboard showAll` without creating duplicate instances.
- **Persistent Layout** — Per-widget monitor, position, size, and visibility are stored atomically in `widgets.json` and clamped below the 48 px Top Rail.

### Utility Center & Integrated Overlays (Lazy-Loaded)
All modules load strictly on demand via QML `Loader` and unload immediately when collapsed or switching tabs:
- **Music, Synced Lyrics & 10-Band Equalizer** — Native MPRIS playback controls, seekable progress bar, real-time synced/plain lyrics powered by LRCLIB + local XDG cache (`scripts/fetch-lyrics.py`) with D-Bus MPRIS position anchoring, click-to-seek lines, `±0.5s` offset nudge, and a real 10-band PipeWire/EasyEffects equalizer with built-in and custom presets.
- **Application & File Search** — Native `.desktop` app launcher with real application icons, keyboard navigation, local recency ranking, and debounced on-demand file search (`scripts/search-files.py`).
- **File Shelf** — Quick-access pin board for favorite files/folders (`file-shelf.json`, stores paths only), missing-path badges, `xdg-open`, and `wl-copy`.
- **Task Manager** — On-demand `/proc` CPU/RAM history charts, per-process sparklines, sort/filter, and verified PID+`starttime` `SIGTERM`/`SIGKILL` confirmation (`scripts/proc-snapshot.py`, `scripts/proc-kill.py`).
- **Screen Time** — Event-driven Hyprland active-app tracker (`appClass` + duration only, never window titles) with 7-day bar chart, donut breakdown, and daily comparison (`scripts/screen-time-history.py`).
- **Wallpaper Manager** — Multi-monitor output selector (`eDP-1`, `DP-1`, `All`), live per-monitor previews, bundled Cozy Retro assets, and virtualized thumbnail grid (`cacheBuffer: 0`).
- **Notifications** — Integrated `NotificationServer` with app grouping, actions, inline reply, Do Not Disturb, and bounded 50-item history (`notifications-history.json`, bodies never logged).
- **Quick Controls** — Native PipeWire volume/mute, **per-app PipeWire audio routing & output mixer** (`scripts/audio-routing.py`, e.g. Spotify → Bluetooth and Brave/YouTube → Laptop Speaker simultaneously), brightness (`brightnessctl`), UPower battery readout, NetworkManager Wi-Fi list/scan/connect/disconnect with masked transient password entry, and BlueZ paired/discovered device management.
- **Clipboard History (`Super + C`)** — Lightweight Cozy Retro `cliphist` panel with instant keyboard focus, search, copy, delete, clear, and automatic `wl-paste --watch cliphist store` watcher recovery (`scripts/clipboard-helper.py`).
- **Centralized Settings** — Lazy-loaded settings hub (`SettingsStore.qml` + `Settings.qml`) for Appearance (including live window transparency & blur), Desktop (Top Rail / Dynamic Island / Workspace / Dashboard toggles), Widgets, Clock (`12H`/`24H`, seconds, timezone), Behavior, and **on-demand GitHub Updates** (`scripts/update-dotfiles.py`), persisted atomically to `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/settings.json`.
- **Power Menu (`Super + X`)** — Compact keyboard-navigable Lock, Suspend, Logout, Reboot, and Shutdown overlay with safety confirmation for destructive actions.

### Dynamic Theme
- **Matugen 4.2.0 Integration** — Automatically extracts wallpaper tones into XDG cache (`colors.json` and `hyprland-colors.lua`) with SHA-256 deduplication, `flock` concurrency protection, atomic staging/rename, and automatic fallback preservation on failure.
- **Readability-Safe Cozy Retro Harmony** — `RetroTokens.qml` harmonizes live Matugen tones with calibrated blend weights so warm ivory paper cards, deep espresso ink, and Flip Clock digits keep crisp legibility across light, dark, or saturated wallpapers.
- **Multi-Monitor Wallpaper Persistence** — `scripts/set-wallpaper.sh` applies wallpapers per output (`awww img -o <OUTPUT>`) and persists assignments; `scripts/restore-wallpapers.sh` restores each monitor independently on startup.
- **Software Rendering Compatible** — Zero GPU blur shaders (`PaperCard` stepped shadows + `Canvas` circular clipping), tested cleanly under `QT_QUICK_BACKEND=software`.

---

## Requirements

Packages are **never installed automatically**. Review the manifests under [`packages/`](packages/) before installing with `pacman`.

### Required Packages

| Category | Packages | Manifest | Purpose |
|---|---|---|---|
| Base tooling | `git`, `stow`, `lua`, `bash`, `foot` | [`packages/base.txt`](packages/base.txt) | Deployment, script helpers, default terminal |
| Compositor & portals | `hyprland` (`0.57.0+`), `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `hyprpolkitagent` | [`packages/desktop.txt`](packages/desktop.txt) | Wayland compositor (Lua API), portals, polkit |
| Shell & Qt6 | `quickshell` (`0.3.2+`), `qt6-wayland`, `qt6-declarative`, `qt6-svg` | [`packages/desktop.txt`](packages/desktop.txt) | Unified QML shell runtime |
| Audio, backlight & fonts | `pipewire`, `wireplumber`, `brightnessctl`, `ttf-jetbrains-mono-nerd`, `noto-fonts`, `noto-fonts-emoji` | [`packages/desktop.txt`](packages/desktop.txt) | Volume/audio, brightness, typography & Nerd glyphs |
| Connectivity & theming | `networkmanager`, `bluez`, `matugen` (`4.2.0+`) | [`packages/desktop.txt`](packages/desktop.txt) | Wi-Fi, Bluetooth, dynamic theme generation |

> **Intentionally excluded:** `waybar`, `swaync`, `dunst`, `mako`, `hyprpaper`, `swww`, `swaybg` — replaced by Quickshell and `awww` to prevent duplicate daemons.

### Optional Feature Dependencies ([`packages/optional.txt`](packages/optional.txt))

Features degrade gracefully when optional packages are absent, but require them for full functionality:

| Feature | Packages Required |
|---|---|
| Multi-monitor wallpaper switching & restore | `awww` (`0.12.1+`) |
| Real 10-band audio equalizer | `easyeffects` |
| Synced music lyrics & local cache | `python` (stdlib only, no API key required) |
| Google Calendar ICS sync & recurrence | `python`, `python-icalendar`, `python-dateutil` |
| Pomodoro completion notifications | `libnotify` (`notify-send`) |
| Screenshots & clipboard history | `grim`, `slurp`, `wl-clipboard` (`wl-copy`, `wl-paste`), `cliphist` |
| Media key CLI & screen locking | `playerctl`, `hyprlock`, `hypridle` |
| Optional CLI / linting tools | `bluez-utils`, `luacheck`, `stylua`, `jq`, `btop` |

### Tested Runtime Baseline
- **OS:** Arch Linux (`Linux 7.2.11-arch1-1`)
- **Hardware:** AMD Ryzen 5 5500U, Radeon iGPU (`Mesa 26.2`), 7.1 GiB RAM, dual 1920×1080@60 Hz (`eDP-1` + `DP-1`)
- **Stack:** Hyprland `0.57.0`, Quickshell `0.3.2`, Qt `6.12.0`, Matugen `4.2.0`, `awww 0.12.1`
- **Renderer:** `QT_QUICK_BACKEND=software` scoped strictly to Quickshell via `autostart.lua`

---

## Installation Guide

### Quick Install (One-Liner)

Run the remote bootstrapper directly on Arch Linux — it clones the repository (default: `~/arch-dotfiles`), checks missing packages with confirmation, backs up any conflicting `~/.config/` directories safely, and deploys symlinks via GNU Stow:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/Kiana0130/arch-dotfiles/main/install.sh)"
```

*(You can override the clone location with `ARCH_DOTFILES_DIR=~/Projects/arch-dotfiles`, or preview safely first by appending `-- --dry-run`.)*

---

### Manual / Step-by-Step Installation

`install.sh` resolves all paths relative to the cloned repository directory (works from any path).

#### 1. Clone the repository
```bash
git clone https://github.com/Kiana0130/arch-dotfiles.git
cd arch-dotfiles
```

#### 2. Inspect dependencies (read-only)
```bash
./install.sh --check-deps
```
Install any missing core packages (and desired optional packages) from [`packages/`](packages/) using `pacman` before deploying — or run `./install.sh --interactive` for the guided wizard.

#### 3. Run a dry-run first (default mode, read-only)
```bash
./install.sh
```
Dry-run verifies repository integrity, checks GNU Stow and core binaries, inspects `~/.config/{hypr,quickshell,matugen}` for existing conflicts, and runs `stow --simulate` without modifying any file.

#### 4. Back up conflicts and deploy with GNU Stow
If you already have `~/.config/hypr`, `~/.config/quickshell`, or `~/.config/matugen`, back up **only** the conflicting targets and deploy in one safe flow:
```bash
./install.sh --backup-conflicts --install all
```
- `--backup-conflicts` moves only conflicting targets into `${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/backups/<YYYYMMDD-HHMMSS>/` while preserving directory structure.
- `--install` uses `stow --restow` (never `stow --adopt`) to create relative symlinks:
  - `~/.config/hypr` → `<repo>/stow/hyprland/.config/hypr` → `<repo>/hyprland`
  - `~/.config/quickshell` → `<repo>/stow/quickshell/.config/quickshell` → `<repo>/quickshell`
  - `~/.config/matugen` → `<repo>/stow/matugen/.config/matugen` → `<repo>/matugen`

### 5. Verify symlinks and configuration syntax
```bash
ls -la ~/.config/hypr ~/.config/quickshell ~/.config/matugen
Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
```

### 6. Reload / start desktop components (manual step)
`install.sh` never restarts your active desktop session automatically. When ready:
```bash
# Stop any legacy bar/notification daemons if running (optional)
# systemctl --user disable --now waybar.service swaync.service

# Reload Hyprland
hyprctl reload

# Start (or cleanly restart) Quickshell with the recommended software renderer
pkill -x quickshell 2>/dev/null || true
systemd-run --user --collect --quiet --unit=arch-dotfiles-quickshell \
  --setenv=QT_QUICK_BACKEND=software \
  --setenv=QT_LOGGING_RULES=qt.qpa.wayland.textinput=false \
  quickshell -n
```

### 7. Apply initial Cozy Retro wallpapers (optional)
```bash
./scripts/set-wallpaper.sh --output DP-1 ./quickshell/assets/cozy-retro/komorebi-parchment-desk.png
./scripts/set-wallpaper.sh --output eDP-1 ./quickshell/assets/cozy-retro/komorebi-reading-nook.png
```
*(Or pick monitors and wallpapers visually from **Dynamic Island → Wallpapers**.)*

---

## `install.sh` Usage Reference

| Flag / Argument | Default | Effect on System | Notes & Safety |
|---|---|---|---|
| *(remote curl one-liner)* | Auto when run via `curl` | Clones repo & launches `--interactive` wizard | Reads prompts from `/dev/tty`; supports `ARCH_DOTFILES_DIR` & forwarding flags (`-- --dry-run`). |
| `-i`, `--interactive` | Off | Guided setup: optional package install + conflict backup + Stow deploy | Asks explicit `[Y/n]` confirmation before running `pacman`/`yay`/`paru` or modifying `~/.config/`. |
| *(no flags)* / `--dry-run` | **Default (local)** | **None (read-only)** | Checks dependencies, symlinks, conflicts, and runs `stow --simulate`. |
| `--check-deps` | Off | **None (read-only)** | Audits required and optional runtime binaries in `PATH`. |
| `--backup-conflicts` | Off | Moves **only** conflicting `~/.config/<target>` entries to timestamped backup | Can be run alone (`backup-only`) or combined with `--install`. Never deletes data. |
| `--install` | Off | Creates/refreshes GNU Stow symlinks under `~/.config/` | Refuses to run if unresolved conflicts remain or if `stow` is missing. Idempotent. |
| `--uninstall` | Off | Runs `stow --delete` for symlinks belonging to this repo | Never touches `~/.local/share/arch-dotfiles/` or backups. |
| `-h`, `--help` | Off | Prints usage help and exits | Matches this README reference. |
| `hyprland` / `quickshell` / `matugen` / `all` | `all` | Selects which Stow package(s) to target | Combine freely, e.g. `./install.sh --install hyprland quickshell`. |

**Hard safety limits built into `install.sh`:**
- Refuses to run as `root` / `sudo`.
- Non-interactive flags (`--dry-run`, `--check-deps`, `--backup-conflicts`, `--install`, `--uninstall`) never invoke `sudo`, `pacman`, or AUR helpers.
- Never uses `stow --adopt` and never silently overwrites existing files.
- Refuses destructive modes if `XDG_CONFIG_HOME` does not match `~/.config` (since Stow targets `.config/`).
- Includes an `ERR` trap that reports any failure line and preserves already-created backups.

---

## User Guide

### Desktop & Widgets
- **Show / Hide Dashboard:** Press `Super + D` (or `Super + S`), or toggle **Dashboard** inside the Utility Center `Widgets` panel.
- **Move / Drag Widgets:** Grab anywhere along the widget's **top header strip** (marked with `⋮⋮`), card padding border, or the top leather edge of the Daily Journal and drag smoothly. Positions save automatically on release.
- **Move Widget to Another Monitor:** Hover the widget and click `⇄ <monitor>` in its header bar.
- **Lock / Unlock a Widget:** Click the lock icon (`󰌿` / `󰌾`) in the widget header to prevent accidental dragging or resizing.
- **Enter Resize Mode:** Click `⤢` on a single widget, press `Super + Shift + D` for global Resize Mode, or toggle **Resize Mode** in Utility Center → `Widgets`.
- **Resize Widgets:** In Resize Mode, click **`−`** / **`+`** for crisp incremental resizing or drag the `22×22` bottom-right corner grip (`⤡`). Minimum/maximum bounds and screen edges are enforced automatically, and sizes persist across restarts.
- **Hide & Recover Widgets:** Click `×` to hide a widget (all data remains intact). To bring it back, open **Dynamic Island → `Widgets`** (or **`Settings → Widgets`**) and click **Restore** or **Show All**.
- **Top Rail Clock & Date:** Click the right-side clock/date capsule to toggle the Dashboard, or right-click it to switch between `12H` and `24H` time.

### Dynamic Island & Utility Center
- **Open / Close:** Click the center Dynamic Island pill or press `Super + A`. Close with `Escape`, clicking outside the panel, or clicking **Collapse**.
- **Pin / Keep Open:** Click **`󰐃 Pin`** in the Utility Center header to keep Dynamic Island pinned open on top while clicking or typing in other applications (ideal for following synced lyrics or monitoring tasks). Click **`Pinned`** again to unpin, or click **Collapse** to close immediately.
- **Quick Panels:** Open **Widgets**, **Clipboard** (`Super + C`), **Settings**, or **Power Menu** (`Super + X`) directly from the header bar.
- **Switch Utilities:** Click any tab in the 4×2 grid, use `Ctrl + Tab` / `Ctrl + Shift + Tab`, `Alt + Left/Right`, `Ctrl + 1`–`8`, or open a specific tab directly via Hyprland shortcuts (`Super + Space` for Search, `Super + M` for Music, etc.).

### Wallpaper & Dynamic Theme
- **Per-Monitor Assignment:** Open **Dynamic Island → Wallpapers**, click `eDP-1`, `DP-1`, or `All`, select a wallpaper (bundled Cozy Retro assets or your own), and click **Apply** (or double-click a tile).
- **Matugen Hot Reload:** Applying a wallpaper automatically runs Matugen `4.2.0`, updates Hyprland window borders via `hyprctl --batch`, and reloads `Theme.qml` / `RetroTokens.qml` live without restarting Quickshell.
- **Startup Restoration:** `hyprland/modules/autostart.lua` invokes `scripts/restore-wallpapers.sh` once on session start to restore each monitor's saved wallpaper via `awww`.

### Productivity Suite
- **Sticky Notes:** Click `+` to pin a note, click any card to edit Title or Body inline (multi-character typing with 600 ms debounced autosave), click the colored dot to cycle paper tint, or click `Done` / `Esc` to finish.
- **Daily Journal:** Use `‹` / `›` or `Today` to switch dates, pick a mood chip, and click either notebook page to write; entries autosave per date.
- **Today's To-Do:** Click `Add a task...`, toggle `Today` / `Any`, press `Enter` (or `+`) to add, click checkboxes to complete, hover rows for inline edit (`✎`) or delete (`×`). Daily Progress updates reactively.
- **Pomodoro:** Select `Focus`, `Short`, or `Long`, adjust minutes if needed, and use `START` / `PAUSE` / `RESET`.
- **Calendar & Agenda (Optional Google Calendar Read-Only ICS):**
  1. Create the secret file outside Git with `chmod 600`:
     ```bash
     mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets"
     chmod 700 "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets"
     cp scripts/calendar-url.example "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url"
     chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url"
     # Paste your private read-only ICS URL into calendar-url
     ```
  2. Run `python3 scripts/sync-gcal.py` (or optionally enable [`scripts/systemd/arch-dotfiles-gcal-sync.timer`](scripts/systemd/arch-dotfiles-gcal-sync.timer) for 60-minute background sync).

### Utilities
- **Music, Synced Lyrics & Equalizer:** Switch between `Player` and `10-Band EQ` inside the Music tab. Lyrics fetch automatically on demand from LRCLIB, cache locally for instant offline replay, stay anchored to live D-Bus MPRIS playback position, support clicking any synced line to seek, and include `−` / `+` (`±0.5s`) sync offset tuning. In `10-Band EQ`, pick a built-in preset (`Flat`, `Vocal`, `Bass Boost`, `Treble Boost`, `Pop`, `Rock`, `Classical`, `Jazz`, `Podcast`), fine-tune the 10 bands, or save/delete custom presets (applies live via EasyEffects).
- **Search:** Type to filter `.desktop` apps and user files simultaneously; use arrow keys and `Enter` to launch/open.
- **File Shelf:** Paste a path (e.g. `~/Documents`) and click `Pin` to keep quick-open / copy-path shortcuts without duplicating files.
- **Quick Controls:** Toggle/scan/connect Wi-Fi networks (password prompts stay masked and transient), pair/connect/disconnect Bluetooth devices, and adjust PipeWire volume or screen brightness.

---

## Keyboard Shortcuts

Verified directly from [`hyprland/modules/keybinds.lua`](hyprland/modules/keybinds.lua) and Quickshell QML handlers.

### Hyprland Shortcuts

| Shortcut | Action |
|---|---|
| `Super + Return` | Open terminal (`foot`) |
| `Super + B` | Launch Brave |
| `Super + E` | Launch Dolphin file manager |
| `Super + L` / `XF86PowerOff` | Lock screen (`hyprlock`) |
| `Super + Q` | Close active window |
| `Super + F` | Toggle fullscreen |
| `Super + Shift + F` | Toggle floating window |
| `Super + P` | Toggle dwindle pseudo-tiling |
| `Super + J` | Toggle dwindle split orientation |
| `Super + R` | Reload Hyprland (`hyprctl reload`) |
| `Super + Shift + Q` | Exit Hyprland session |
| `Super + Arrow Keys` | Move focus left / right / up / down |
| `Super + Ctrl + Arrow Keys` | Move active window left / right / up / down |
| `Super + Shift + Arrow Keys` | Resize active window (`±50 px`, repeating) |
| `Super + 1..9, 0` | Switch to workspace `1..10` |
| `Super + Shift + 1..9, 0` | Move active window to workspace `1..10` |
| `Super + \`` / `Super + Shift + \`` | Toggle / move window to scratchpad (`special:magic`) |
| `Super + Scroll Up / Down` | Cycle occupied workspaces (`e-1` / `e+1`) |
| `Super + Left Drag / Right Drag` | Drag / resize window with mouse |
| `3-Finger Swipe Left / Right` | Touchpad workspace swipe |
| `Super + Shift + S` | Region screenshot (`grim` + `slurp`) to clipboard |
| `Print` / `Super + Print` | Region / fullscreen screenshot saved to `~/Pictures/Screenshots/` & copied |
| `XF86Audio*` / `Super + Shift + Space` | PipeWire volume/mute (`wpctl`) & media playback (`playerctl`) |
| `XF86MonBrightnessUp / Down` | Adjust screen brightness (`brightnessctl`) |

### Dashboard & Widget Shortcuts

| Shortcut | Action |
|---|---|
| `Super + D` or `Super + S` | Toggle Productivity Dashboard visibility |
| `Super + Shift + D` | Toggle global Layout Edit / Resize Mode |
| `Esc` *(inside Sticky Notes / Journal / Todo input)* | Exit typing & release `OnDemand` keyboard focus |
| `Enter` *(inside Todo Add / Inline Edit)* | Submit new task or commit inline edit |

### Dynamic Island Shortcuts

| Shortcut | Action |
|---|---|
| `Super + A` | Toggle Dynamic Island |
| `Super + C` | Toggle Cozy Retro **Clipboard History** (`cliphist`) |
| `Super + X` | Toggle Cozy Retro **Power Menu** (Lock, Suspend, Logout, Reboot, Shutdown) |
| `Super + Space` | Open Dynamic Island → **Search** |
| `Super + M` | Open Dynamic Island → **Music** |
| `Super + W` | Open Dynamic Island → **Wallpapers** |
| `Super + N` | Open Dynamic Island → **Notifications** |
| `Super + V` | Open Dynamic Island → **Quick Controls** |
| `Super + Shift + B` | Open Dynamic Island → **Task Manager** |
| `Esc` *(when Island is open)* | Cancel active sub-input or collapse Dynamic Island |

### Utility Navigation Shortcuts (Inside Open Utility Center)

| Shortcut | Action |
|---|---|
| `Ctrl + Tab` / `Ctrl + Shift + Tab` | Next / previous utility tab |
| `Alt + Right` / `Alt + Left` | Next / previous utility tab |
| `Ctrl + 1` … `Ctrl + 8` | Jump directly to utility tab 1–8 |
| `Up / Down / Left / Right` + `Enter` *(in Search)* | Navigate and launch selected app or file |

---

## Customization

- **Hyprland Per-Machine Overrides:** Keep monitor or machine-specific settings in untracked `*.local.lua` files (already matched by [`.gitignore`](.gitignore)) so `git pull` stays conflict-free.
- **Design System & Colors:** Edit Cozy Retro base tokens and Matugen harmonization weights in [`quickshell/themes/RetroTokens.qml`](quickshell/themes/RetroTokens.qml) or template mappings in [`matugen/templates/`](matugen/templates/).
- **Add Your Own Wallpapers:** Place images (`.png`, `.jpg`, `.jpeg`, `.webp`, `.avif`) in `~/Pictures/Wallpapers`, or point to a custom folder via `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/wallpapers.json`:
  ```json
  { "directory": "~/Pictures/MyWallpapers" }
  ```
- **Personal Runtime Data (Never Tracked in Git):**

| Data Type | XDG Location | Files |
|---|---|---|
| Desktop preferences | `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/` | `settings.json`, `wallpapers.json` (optional) |
| Productivity & utility data | `${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/` | `widgets.json`, `todo.json`, `notes.json`, `agenda.json`, `file-shelf.json`, `notifications-history.json`, `equalizer.json`, `journal/YYYY-MM-DD.json`, `screen-time/YYYY-MM-DD.json` |
| State & installer backups | `${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/` | `pomodoro.json`, `gcal-sync-status.json`, `theme-state.json`, `selected-wallpaper.json`, `backups/<timestamp>/` |
| Generated Matugen & lyrics cache | `${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/` | `theme/colors.json`, `theme/hyprland-colors.lua`, `lyrics/<hash>.json` |
| Private secrets (`chmod 600`) | `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/` | `calendar-url` |

---

## Performance & Software Rendering

Benchmark measured in an isolated XDG environment on Arch Linux (AMD Ryzen 5 5500U, 7.1 GiB RAM, dual 1920×1080@60 Hz, Quickshell `0.3.2`, Qt `6.12.0`, Mesa `26.2`) using `/proc/<pid>/smaps_rollup` across all 7 dashboard widgets and 8 lazy-loaded utility tabs:

| Renderer Mode | Startup (IPC Ready) | Idle RSS | Idle PSS | Threads | Idle CPU | Active CPU |
|---|---:|---:|---:|---:|---:|---:|
| Default (`radeonsi` threaded GL) | 900.4 ms | 299.49 MiB | 244.26 MiB | 72 | 0.00% | 0.70% |
| `QSG_RENDER_LOOP=basic` | 828.6 ms | 275.22 MiB | 225.37 MiB | 64 | 0.00% | 0.58% |
| **`QT_QUICK_BACKEND=software`** | **416.7 ms** | **113.52 MiB** | **81.71 MiB** | **8** | **0.00%** | **0.46%** |

Because Cozy Retro Planner uses stepped zero-blur shadows and `Canvas` 2D clipping, scoping `QT_QUICK_BACKEND=software` strictly to Quickshell (`autostart.lua`) cuts idle PSS by **66.5%** and threads from **72 → 8** without affecting GPU acceleration in browsers or games.

---

## Troubleshooting

- **Quickshell won't start or shows QML errors:**
  Check logs and run Qt6 `qmllint` (note: on Arch Linux, Qt6's linter is `/usr/lib/qt6/bin/qmllint`):
  ```bash
  journalctl --user -u arch-dotfiles-quickshell.service -n 80 --no-pager
  LC_ALL=C.UTF-8 /usr/lib/qt6/bin/qmllint -I /usr/lib/qt6/qml -I ./quickshell quickshell/**/*.qml
  ```
- **Hyprland configuration errors:**
  ```bash
  Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
  hyprctl rollinglog | tail -n 50
  ```
- **Wallpaper not changing or conflicting daemon error:**
  Ensure only `awww-daemon` is running (stop `hyprpaper`, `swww-daemon`, or `swaybg` if active) and verify `awww query`.
- **Matugen colors did not update:**
  Run `./scripts/set-wallpaper.sh --force <image>` in a terminal to view validation messages. On invalid images or Matugen errors, the previous valid `colors.json` is preserved automatically.
- **GNU Stow reports conflicts:**
  Run `./install.sh` (dry-run) to list conflicting paths, then `./install.sh --backup-conflicts --install all` to move conflicting targets into a timestamped backup safely.
- **Audio equalizer inactive:**
  Verify `easyeffects` is installed and run `python3 scripts/apply-equalizer.py --probe`. Ensure `easyeffects --service-mode` is running in your PipeWire session.
- **Clipboard history empty on `Super + C`:**
  Verify `wl-clipboard` and `cliphist` are installed and that the user watchers are active (`systemctl --user status arch-dotfiles-cliphist-text arch-dotfiles-cliphist-image`). Opening `Super + C` also auto-starts missing watchers on Wayland sessions.
- **Wi-Fi or Bluetooth lists empty in Quick Controls:**
  Verify `NetworkManager.service` and `bluetooth.service` are enabled/active (`systemctl status NetworkManager bluetooth`).
- **Accidentally hid a widget or cannot move it:**
  Open **Dynamic Island → `Widgets`** (or **`Settings → Widgets`**) → **Show All** (or run `quickshell ipc call dashboard showAll`). If a widget won't move, verify its header lock icon (`󰌾`) is unlocked.

---

## Uninstallation & Backup

### Remove Stow symlinks (preserves all personal data)
```bash
./install.sh --uninstall all
```

### Restore a previous config backup
```bash
ls "${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/backups/"
# Example:
# mv "${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/backups/<timestamp>/.config/hypr" ~/.config/hypr
```

### Back up & restore personal planner data
```bash
# Backup
tar -czf "arch-dotfiles-data-$(date +%F).tar.gz" -C "${XDG_DATA_HOME:-$HOME/.local/share}" arch-dotfiles

# Restore
tar -xzf arch-dotfiles-data-YYYY-MM-DD.tar.gz -C "${XDG_DATA_HOME:-$HOME/.local/share}"
```

---

## Project Structure

```text
arch-dotfiles/
├── README.md
├── .gitignore
├── install.sh                       # Portable safe GNU Stow installer (--dry-run default)
├── docs/
│   ├── assets/screenshots/          # Real live screenshots used in README
│   └── prompts/                     # Specification & phased design notes
├── hyprland/                        # Canonical Hyprland 0.57.0+ Lua configuration
│   ├── hyprland.lua
│   └── modules/                     # animations, autostart, environment, input, keybinds, monitors, theme, window-rules
├── quickshell/                      # Canonical Quickshell 0.3.2 (Qt6/QML) shell
│   ├── shell.qml
│   ├── assets/cozy-retro/           # Bundled 1920x1080 Cozy Retro wallpapers
│   ├── dashboard/                   # DashboardCore, WidgetContainer + 7 productivity widgets
│   ├── utility/                     # Island, Osd, WorkspaceIndicator, SystemStatus, 8 lazy utilities + Clipboard, Settings, PowerMenu
│   ├── services/                    # Reactive stores (Settings, Layout, Clock, Todo, Notes, Journal, Pomodoro, Calendar, Music, Equalizer, FileShelf, ScreenTime, Notifications, SystemStatus)
│   └── themes/                      # RetroTokens, PaperCard, Theme (Matugen hot-reload)
├── matugen/                         # Matugen 4.2.0 config & templates
│   ├── config.toml
│   └── templates/                   # quickshell-colors.json, hyprland-colors.lua
├── scripts/                         # On-demand & startup helpers (zero persistent custom daemons)
│   ├── set-wallpaper.sh             # Atomic awww + Matugen + Hyprland border pipeline
│   ├── restore-wallpapers.sh        # One-shot per-monitor startup wallpaper restore
│   ├── list-wallpapers.py           # Bundled + user wallpaper scanner
│   ├── apply-equalizer.py           # PipeWire / EasyEffects 10-band EQ controller
│   ├── fetch-lyrics.py              # On-demand LRCLIB synced/plain lyrics fetcher & cache
│   ├── clipboard-helper.py          # cliphist list/copy/delete/clear + watcher ensure helper
│   ├── audio-routing.py             # PipeWire per-app output routing & mixer helper (pactl)
│   ├── update-dotfiles.py           # Safe on-demand GitHub update checker & applier
│   ├── sync-gcal.py                 # Private read-only ICS calendar sync
│   ├── screen-time-history.py       # Multi-day screen time analytics aggregator
│   ├── proc-snapshot.py             # Direct /proc CPU/RAM/process sampler
│   ├── proc-kill.py                 # PID + starttime verified process terminator
│   ├── search-files.py              # On-demand debounced file search helper
│   ├── calendar-url.example
│   └── systemd/                     # Optional arch-dotfiles-gcal-sync.{service,timer}
├── packages/                        # Arch package manifests (base, desktop, optional)
└── stow/                            # GNU Stow symlink layer (hyprland, quickshell, matugen)
```

---

## License & Credits

- **License:** No `LICENSE` file is currently included in this repository. All rights remain reserved by the repository author until an explicit license file is added.
- **Built With & Credits:**
  - [Hyprland](https://hyprland.org/) (`0.57.0` Lua API)
  - [Quickshell](https://quickshell.outfoxxed.me/) (`0.3.2`, Qt6/QML)
  - [Matugen](https://github.com/InioX/matugen) (`4.2.0`)
  - [awww](https://codeberg.org/LGFae/awww) (`0.12.1`)
  - [EasyEffects](https://github.com/wwmm/easyeffects), [LRCLIB](https://lrclib.net/), & [cliphist](https://github.com/sentriz/cliphist)
  - [GNU Stow](https://www.gnu.org/software/stow/)
  - Visual design language and Cozy Retro wallpaper explorations created with Google Stitch; typography via JetBrainsMono Nerd Font, Google Sans, and Noto Sans.
