# arch-dotfiles

Custom Arch Linux desktop configuration built from scratch around one principle:

**One compositor, one shell, one ecosystem.**

- **Compositor:** Hyprland `0.57.0+` (canonical Lua configuration)
- **Shell:** Quickshell `0.3.2+` (`QML/Qt6`) — integrated Productivity Dashboard (`WlrLayer.Bottom`) + Dynamic Island Utility Center (`WlrLayer.Top`)
- **Theme:** Matugen `4.2.0+` dark-base dynamic accents generated from wallpaper
- **Wallpaper Backend:** Single backend (`awww 0.12.1`) via `scripts/set-wallpaper.sh`
- **Deployment:** GNU Stow (single source of truth via relative symlinks)
- **Default terminal:** `foot`

> **Current status:** Phases 2–7 implemented and audited. Deployment to `~/.config/` via GNU Stow is **opt-in** and never performed automatically; existing desktop configurations and legacy daemons are left untouched until you explicitly migrate.

---

## Target & Verified Environment

| Item | Verified Baseline |
|---|---|
| OS / Kernel | Arch Linux, Linux `7.2.11-arch1-1` |
| CPU / GPU | AMD Ryzen 5 5500U with Radeon Graphics (Mesa `1:26.2.6-1`) |
| RAM (`free -h`) | `7.1 GiB` usable RAM |
| Session / Monitors | Wayland, tested on dual 1920×1080@60Hz (`eDP-1` + `DP-1`, scale `1`) |
| Compositor | Hyprland `0.57.0` (Lua configuration) |
| Shell / Qt | Quickshell `0.3.2`, `qt6-base 6.12.0-3` |
| Theme / Wallpaper | Matugen `4.2.0`, `awww 0.12.1` |
| Deployment | GNU Stow (`stow`, official `extra` repo) |

---

## Features

### 1. Productivity Dashboard (`quickshell/dashboard/`, `WlrLayer.Bottom`)
Every widget wraps `WidgetContainer.qml` (free placement, drag/resize in Edit mode, lock/unlock, show/hide, monitor-aware clamping via `LayoutStore.qml`, keyboard focus `None` by default and `OnDemand` only while editing):

- **Clock (`Clock.qml`)** — Native `SystemClock`, minute precision by default (optional `:ss` and 12h/24h toggles), disabled when hidden.
- **Todo (`Todo.qml`)** — Add, check, inline edit, delete, `Today`/`Any` date toggle, empty state, corrupt-file backup, atomic JSON (`todo.json`).
- **Daily Progress (`Progress.qml`)** — Reactive daily completion ratio directly from `TodoStore` (today's tasks + active/today-completed undated tasks; zero polling, division-by-zero safe).
- **Sticky Notes (`StickyNotes.qml`)** — Multi-note tabs, color tags, debounced local autosave (`notes.json`), empty state.
- **Pomodoro (`Pomodoro.qml`)** — Focus / Short Break / Long Break, monotonic `ElapsedTimer` (drift-free), cross-restart persistence (`pomodoro.json`), `notify-send` completion alerts, zero idle timer when stopped.
- **Daily Journal (`Journal.qml`)** — Per-date local files (`journal/YYYY-MM-DD.json`), date navigation, optional mood tag, debounced autosave, private (never logged).
- **Calendar & Agenda (`Calendar.qml`)** — Monthly grid, date selection, cached Google Calendar read-only ICS agenda (`agenda.json`), clear status distinguishing `Synced` vs `Offline (cached)` vs `Not configured`.

### 2. Dynamic Island Utility Center (`quickshell/utility/`, `WlrLayer.Top`)
Compact top-center pill that expands on click or IPC and closes on `Escape` or outside click (`HyprlandFocusGrab`, no fullscreen input blocker). All 8 utility UIs are strictly lazy-loaded (unloaded when collapsed or when switching tabs):

- **Music (`Music.qml`)** — Native `Quickshell.Services.Mpris` playback controls + lightweight collapsed-pill playing indicator.
- **Search (`Search.qml`)** — Native `DesktopEntries` `.desktop` app launcher + debounced, cancellable on-demand user file search (`scripts/search-files.py`, no background indexing daemon).
- **File Shelf (`FileShelf.qml`)** — Path/folder reference shelf (`file-shelf.json`, never copies file contents), missing-path indicator, safe `xdg-open` / `wl-copy`.
- **Wallpapers (`Wallpapers.qml`)** — Virtualized thumbnail grid (`sourceSize: 192x108`, `cacheBuffer: 0`) integrated with `scripts/set-wallpaper.sh`.
- **Task Manager (`TaskManager.qml`)** — Direct `/proc` delta CPU% & RAM reader (`scripts/proc-snapshot.py --stream --interval 2.0`, zero `ps` subprocesses), starts ONLY when open and exits immediately on tab close; safe `SIGTERM` + confirmed `SIGKILL` with PID `starttime` verification (`scripts/proc-kill.py`).
- **Screen Time (`ScreenTime.qml`)** — Event-driven Hyprland IPC (`Hyprland.rawEvent`), stores `appClass` + duration only (never window titles), ignores lockscreens (`hyprlock`), protects against suspend gaps, daily rotation (`screen-time/YYYY-MM-DD.json`) with 8s write debounce.
- **Notifications (`Notifications.qml`)** — Single integrated `Quickshell.Services.Notifications.NotificationServer` (urgency, actions, inline reply, DND, bounded 50-item history in `notifications-history.json`, never logs body).
- **Quick Controls (`QuickControls.qml`)** — Native `Pipewire` (volume/mute, `wpctl` fallback), native `Networking` (Wi-Fi), native `Bluetooth` (BlueZ), and on-demand `brightnessctl` (zero polling).

### 3. Dynamic Dark Theme (`matugen/` + `scripts/set-wallpaper.sh`)
- Matugen `4.2.0` always generates a readable dark base palette with wallpaper-derived accents into `${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/theme/{colors.json,hyprland-colors.lua}`.
- `scripts/set-wallpaper.sh` validates image magic headers, uses `flock` against concurrent runs, deduplicates via SHA-256 hash, stages & validates outputs before atomic `mv -f`, preserves the previous valid theme on failure, updates Hyprland borders via one `hyprctl --batch` call, and hot-reloads Quickshell `Theme.qml` without restarting the shell.

---

## Repository Structure

```text
arch-dotfiles/
├── README.md
├── .gitignore
├── install.sh                    # Safe dry-run / backup / Stow installer
├── docs/prompts/                 # Master specification & Phase 2–7 prompts
├── hyprland/                     # Canonical Hyprland 0.57+ Lua config
│   ├── hyprland.lua
│   └── modules/                  # environment, monitors, input, animations, window-rules, keybinds, autostart, theme
├── quickshell/                   # Canonical Quickshell 0.3.2 shell
│   ├── shell.qml
│   ├── dashboard/                # DashboardCore, WidgetContainer, 7 productivity widgets
│   ├── utility/                  # Island + 8 lazy-loaded utilities
│   ├── services/                 # Singletons (Layout, Todo, Notes, Journal, Pomodoro, Calendar, Music, FileShelf, ScreenTime, Notifications)
│   └── themes/                   # Theme.qml (Matugen watcher + dark fallback)
├── matugen/                      # Matugen 4.2.0 config & templates
│   ├── config.toml
│   └── templates/                # quickshell-colors.json, hyprland-colors.lua
├── scripts/                      # On-demand & scheduled helpers (no custom daemons)
│   ├── set-wallpaper.sh
│   ├── sync-gcal.py
│   ├── calendar-url.example
│   ├── search-files.py
│   ├── list-wallpapers.py
│   ├── proc-snapshot.py
│   ├── proc-kill.py
│   └── systemd/                  # arch-dotfiles-gcal-sync.{service,timer}
├── packages/                     # Official repo manifests (base, desktop, optional)
└── stow/                         # Deployment layer ONLY (relative symlinks, no duplicates)
```

---

## Dependencies & Reasons

No packages are installed automatically. Review manifests in `packages/`:

- [`packages/base.txt`](packages/base.txt) — `git`, `stow`, `lua`, `bash`, `foot` (core tooling & default terminal).
- [`packages/desktop.txt`](packages/desktop.txt) — `hyprland`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `hyprpolkitagent`, `pipewire`, `wireplumber`, `brightnessctl`, fonts, `quickshell`, `qt6-wayland`, `qt6-declarative`, `qt6-svg`, `networkmanager`, `bluez`, `matugen`. Intentionally excludes `waybar`, `swaync`, `dunst`, and `mako` to prevent duplicate daemons.
- [`packages/optional.txt`](packages/optional.txt) — `python`, `python-icalendar`, `python-dateutil`, `libnotify` (Phase 4 calendar sync & Pomodoro alerts), `awww` (Phase 6 single wallpaper backend), `playerctl`, `bluez-utils`, `wl-clipboard`, `hyprlock`, `hypridle`, `grim`, `slurp`, `luacheck`, `btop`.

---

## Local Data, Privacy & Backup / Restore

All personal data, secrets, caches, and generated themes live **outside** this repository:

| Category | XDG Location | Files |
|---|---|---|
| Productivity & utility data | `${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/` | `widgets.json`, `todo.json`, `notes.json`, `agenda.json`, `file-shelf.json`, `notifications-history.json`, `journal/YYYY-MM-DD.json`, `screen-time/YYYY-MM-DD.json` |
| Runtime state & installer backups | `${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/` | `pomodoro.json`, `gcal-sync-status.json`, `theme-state.json`, `selected-wallpaper.json`, `backups/<timestamp>/` |
| Generated theme cache | `${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/theme/` | `colors.json`, `hyprland-colors.lua` |
| Private secrets (`chmod 600`) | `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/` | `calendar-url` |

**Backup personal data:**
```bash
tar -czf "arch-dotfiles-data-$(date +%F).tar.gz" -C "${XDG_DATA_HOME:-$HOME/.local/share}" arch-dotfiles
```

**Restore personal data:**
```bash
tar -xzf arch-dotfiles-data-YYYY-MM-DD.tar.gz -C "${XDG_DATA_HOME:-$HOME/.local/share}"
```

---

## Private Google Calendar ICS Setup (Read-Only)

Never paste or commit your private ICS URL to Git, QML, or logs.

1. Create the secret file outside the repo with strict `600` permissions:
   ```bash
   mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets"
   chmod 700 "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets"
   cp scripts/calendar-url.example "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url"
   chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url"
   # Edit calendar-url locally and paste your Google Calendar "Secret address in iCal format"
   ```
2. Test sync manually:
   ```bash
   python3 scripts/sync-gcal.py
   ```
3. Optional conservative 60-minute systemd user timer (enable only when ready):
   ```bash
   mkdir -p ~/.config/systemd/user
   cp scripts/systemd/arch-dotfiles-gcal-sync.{service,timer} ~/.config/systemd/user/
   systemctl --user daemon-reload
   systemctl --user enable --now arch-dotfiles-gcal-sync.timer
   ```

---

## Wallpaper Backend Selection

- This setup uses **one wallpaper backend only**: `awww` (verified `0.12.1`).
- `scripts/set-wallpaper.sh` checks for conflicting daemons (`hyprpaper`, `swww-daemon`, `swaybg`) and refuses to spawn a second daemon if another is already active.
- Configure your wallpaper directory optionally in `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/wallpapers.json`:
  ```json
  { "directory": "~/Pictures/Wallpapers" }
  ```
- Apply a wallpaper and regenerate the dark theme manually:
  ```bash
  ./scripts/set-wallpaper.sh ~/Pictures/Wallpapers/example.png
  ```

---

## Installation, Update, Rollback & Uninstall

`install.sh` defaults to **dry-run**, never uses `sudo`, and never runs `stow --adopt`.

```bash
# 1. Dry-run (read-only)
./install.sh
./install.sh --dry-run hyprland quickshell matugen

# 2. Back up any conflicting targets in ~/.config/
./install.sh --backup-conflicts hyprland quickshell matugen

# 3. Deploy with GNU Stow (requires `stow` installed)
./install.sh --install hyprland quickshell matugen
```

**Update:**
```bash
git pull --ff-only
stow --restow --dir="$PWD/stow" --target="$HOME" hyprland quickshell matugen
```

**Rollback / Uninstall:**
```bash
stow --delete --dir="$PWD/stow" --target="$HOME" hyprland quickshell matugen
# Optional: restore previous ~/.config/<pkg> from timestamped backup:
ls "${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/backups/"
```

---

## Phase 7 Benchmark Results (Isolated Preview)

Measured on Arch Linux (`7.2.11-arch1-1`), AMD Ryzen 5 5500U (`7.1 GiB` RAM), dual 1920×1080@60Hz, Hyprland `0.57.0`, Quickshell `0.3.2`, `qt6-base 6.12.0-3`, `mesa 1:26.2.6-1`, using identical pre-seeded isolated XDG directories (`/tmp`) with all 7 dashboard widgets + Dynamic Island (8 tabs + 8 PNG wallpaper fixture). RSS/PSS read directly from `/proc/<pid>/smaps_rollup`.

> **Disclosure:** These numbers measure `arch-dotfiles` Quickshell in isolation (pre-migration). Final whole-desktop idle RAM must be re-measured after migrating away from legacy daemons.

| Condition | Startup (IPC ready) | Idle RSS | Idle PSS | Idle Private_Dirty | Idle Threads | Idle FDs | Idle CPU (5s) | Active Workload CPU | Peak Active PSS | Post-Close PSS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Default (`radeonsi` threaded GL) | 900.4 ms | 299.49 MiB | 244.26 MiB | 159.44 MiB | 72 | 43 | 0.00% | 0.70% | 279.64 MiB | 267.58 MiB |
| `QSG_RENDER_LOOP=basic` | 828.6 ms | 275.22 MiB | 225.37 MiB | 140.38 MiB | 64 | 35 | 0.00% | 0.58% | 261.11 MiB | 250.12 MiB |
| `QT_QUICK_BACKEND=software` | **416.7 ms** | **113.52 MiB** | **81.71 MiB** | **51.53 MiB** | **8** | **32** | **0.00%** | **0.46%** | **146.74 MiB** | **135.51 MiB** |

**Key takeaway:** Because the UI is flat and minimalist (no blur/3D shaders), launching Quickshell with `QT_QUICK_BACKEND=software` scoped strictly to Quickshell (never globally via `hl.env`) cut idle PSS by **66.5% (-162.6 MiB)**, threads by **88.9% (72 → 8)**, and startup time by **53.7%** while keeping **0.00% idle CPU**.

---

## Troubleshooting

- **Quickshell notifications warning (`org.freedesktop.Notifications` already registered):** Another daemon (`swaync`, `dunst`, or `mako`) is still running. Quickshell safely avoids conflict and automatically claims the bus name once the legacy daemon is stopped during migration.
- **Calendar shows `Not configured` or `chmod 600` error:** Verify `${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/secrets/calendar-url` exists and has `chmod 600`.
- **Theme didn't update after wallpaper change:** Check `scripts/set-wallpaper.sh` stderr; if Matugen fails or the image header is invalid, the previous valid `colors.json` is preserved automatically.
- **Validate without changing active session:**
  ```bash
  bash -n install.sh scripts/set-wallpaper.sh
  luac -p hyprland/hyprland.lua hyprland/modules/*.lua
  luacheck --globals hl --no-max-line-length -- hyprland
  Hyprland --verify-config -c "$PWD/hyprland/hyprland.lua"
  ```
