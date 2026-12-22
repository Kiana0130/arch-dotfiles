#!/usr/bin/env bash
# =============================================================================
# arch-dotfiles — Per-Monitor Wallpaper Restore (One-Shot Startup Helper)
# =============================================================================
# Restores persisted per-monitor wallpaper assignments from:
#   ${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/selected-wallpaper.json
# using the single wallpaper backend (`awww 0.12.1`).
#
# - Never spawns a conflicting wallpaper backend (hyprpaper / swww / swaybg).
# - Applies each monitor independently (`awww img -o <OUTPUT>`) so DP-1 and
#   eDP-1 keep their distinct wallpapers across restarts.
# - Falls back gracefully to the bundled Cozy Retro Planner wallpaper only when
#   no valid saved selection exists.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
SELECTED_WP_JSON="$STATE_HOME/arch-dotfiles/selected-wallpaper.json"
DEFAULT_WP="$REPO_ROOT/quickshell/assets/cozy-retro/komorebi-parchment-desk.png"

if ! command -v awww >/dev/null 2>&1; then
    exit 0
fi

# Guard: never interfere with another active wallpaper daemon
for other in hyprpaper swww-daemon swaybg; do
    if pgrep -x "$other" >/dev/null 2>&1; then
        exit 0
    fi
done

# Wait briefly for awww-daemon started by Hyprland autostart to become ready
waited=0
while [[ $waited -lt 40 ]]; do
    if awww query >/dev/null 2>&1; then
        break
    fi
    sleep 0.1
    waited=$((waited + 1))
done

if ! awww query >/dev/null 2>&1; then
    exit 0
fi

# Let Wayland outputs settle before querying monitor names
sleep 0.25

# Query currently connected outputs from `awww query` and resolve per-output plan
AWWW_QUERY_OUT="$(awww query 2>/dev/null || true)"

# Resolve per-output wallpaper assignments via Python (safe JSON & output parsing)
mapfile -t PLAN < <(python3 - "$SELECTED_WP_JSON" "$DEFAULT_WP" "$AWWW_QUERY_OUT" <<'PY'
import json, os, re, sys
from pathlib import Path

state_file = Path(sys.argv[1])
default_wp = Path(sys.argv[2])
query_text = sys.argv[3]

# Matches `awww 0.12.1` query lines, e.g.:
#   ": eDP-1: 1920x1080, scale: 1, currently displaying: image: /path/to/wp.png"
#   "DP-1: 1920x1080, scale: 1, currently displaying: ..."
outputs: list[str] = []
seen_outputs: set[str] = set()
for line in query_text.splitlines():
    m = re.match(r"^(?:[^:]*:\s+)?([A-Za-z0-9._-]+):\s+\d+x\d+\b", line.strip())
    if m:
        out_name = m.group(1)
        if out_name not in seen_outputs:
            seen_outputs.add(out_name)
            outputs.append(out_name)

global_path = ""
monitors = {}

if state_file.is_file():
    try:
        data = json.loads(state_file.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            if isinstance(data.get("path"), str):
                global_path = data["path"].strip()
            if isinstance(data.get("monitors"), dict):
                for k, v in data["monitors"].items():
                    if isinstance(k, str) and isinstance(v, str) and k.strip() and v.strip():
                        monitors[k.strip()] = v.strip()
    except Exception:
        pass

def valid_image(p_str: str) -> str:
    if not p_str:
        return ""
    p = Path(p_str).expanduser()
    try:
        if p.is_file() and os.access(p, os.R_OK) and p.stat().st_size > 0:
            return str(p.resolve())
    except OSError:
        return ""
    return ""

fallback = valid_image(global_path) or valid_image(str(default_wp))

if outputs:
    for out in outputs:
        chosen = valid_image(monitors.get(out, "")) or fallback
        if chosen:
            print(f"{out}\t{chosen}")
elif fallback:
    print(f"all\t{fallback}")
PY
)

for entry in "${PLAN[@]}"; do
    out="${entry%%$'\t'*}"
    img="${entry#*$'\t'}"
    if [[ -z "$img" || ! -f "$img" ]]; then
        continue
    fi
    if [[ "$out" == "all" ]]; then
        awww img -a --transition-type none -- "$img" >/dev/null 2>&1 || true
    else
        awww img -o "$out" --transition-type none -- "$img" >/dev/null 2>&1 || true
    fi
done
