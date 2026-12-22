#!/usr/bin/env bash
# =============================================================================
# arch-dotfiles — Wallpaper & Dynamic Dark Theme Pipeline (Phase 6)
# =============================================================================
# - Validates image file (existence, readability, extension, magic bytes).
# - Applies wallpaper using a single backend (awww 0.12.1) without starting
#   conflicting wallpaper daemons (hyprpaper / swww / swaybg).
# - Deduplicates by SHA-256 content hash so Matugen runs ONLY when the image
#   actually changes (or when --force is passed).
# - Generates dark theme via Matugen 4.2.0 into a same-filesystem staging dir,
#   validates JSON + Lua syntax, and atomically replaces cache outputs.
# - On any Matugen/validation failure, preserves the previous valid theme
#   byte-for-byte.
# - Updates Hyprland 0.57+ border colors at runtime with one `hyprctl --batch`
#   call (no compositor restart, no heavy config reload).

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
MATUGEN_DIR="$REPO_ROOT/matugen"
TPL_QUICKSHELL="$MATUGEN_DIR/templates/quickshell-colors.json"
TPL_HYPRLAND="$MATUGEN_DIR/templates/hyprland-colors.lua"

CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"

THEME_DIR="$CACHE_HOME/arch-dotfiles/theme"
COLORS_JSON="$THEME_DIR/colors.json"
HYPR_LUA="$THEME_DIR/hyprland-colors.lua"

STATE_DIR="$STATE_HOME/arch-dotfiles"
THEME_STATE_JSON="$STATE_DIR/theme-state.json"
SELECTED_WP_JSON="$STATE_DIR/selected-wallpaper.json"
LOCK_FILE="$RUNTIME_DIR/arch-dotfiles-set-wallpaper.lock"

FORCE=0
NO_WALLPAPER=0
NO_HYPRLAND=0
SCHEME_TYPE="scheme-tonal-spot"
OUTPUT_TARGET=""
IMAGE_ARG=""

usage() {
    cat <<'EOF'
Usage: set-wallpaper.sh [OPTIONS] <image-path>

Options:
  --output <name>  Apply wallpaper only to specific Wayland output (e.g. eDP-1, DP-1); omit or "all" for all outputs
  --force          Regenerate Matugen theme even if image content hash matches
  --no-wallpaper   Skip wallpaper backend (awww); update theme palette only
  --no-hyprland    Skip runtime hyprctl border color update
  --scheme <type>  Matugen scheme type (default: scheme-tonal-spot)
  -h, --help       Show this help message
EOF
}

log_info() {
    printf '[set-wallpaper] %s\n' "$*"
}

log_err() {
    printf '[set-wallpaper] ERROR: %s\n' "$*" >&2
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force)
            FORCE=1
            shift
            ;;
        --no-wallpaper)
            NO_WALLPAPER=1
            shift
            ;;
        --no-hyprland)
            NO_HYPRLAND=1
            shift
            ;;
        --output|-o)
            if [[ $# -lt 2 ]]; then
                log_err "--output requires a monitor name (e.g. eDP-1, DP-1, or all)"
                exit 2
            fi
            OUTPUT_TARGET="$2"
            shift 2
            ;;
        --scheme)
            if [[ $# -lt 2 ]]; then
                log_err "--scheme requires a value"
                exit 2
            fi
            SCHEME_TYPE="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            if [[ $# -gt 0 ]]; then
                IMAGE_ARG="$1"
                shift
            fi
            ;;
        -*)
            log_err "Unknown option: $1"
            usage >&2
            exit 2
            ;;
        *)
            if [[ "$OUTPUT_TARGET" == "all" ]]; then
    OUTPUT_TARGET=""
fi

if [[ -z "$IMAGE_ARG" ]]; then
                IMAGE_ARG="$1"
            else
                log_err "Unexpected extra argument: $1"
                exit 2
            fi
            shift
            ;;
    esac
done

if [[ "$OUTPUT_TARGET" == "all" ]]; then
    OUTPUT_TARGET=""
fi

if [[ -z "$IMAGE_ARG" ]]; then
    log_err "Missing image path argument."
    usage >&2
    exit 2
fi

if [[ ! -f "$IMAGE_ARG" || ! -r "$IMAGE_ARG" ]]; then
    log_err "Image file does not exist or is not readable: $IMAGE_ARG"
    exit 1
fi

if [[ ! -s "$IMAGE_ARG" ]]; then
    log_err "Image file is empty (0 bytes): $IMAGE_ARG"
    exit 1
fi

IMG_PATH="$(realpath -- "$IMAGE_ARG")"
EXT_LOWER="${IMG_PATH##*.}"
EXT_LOWER="${EXT_LOWER,,}"

case "$EXT_LOWER" in
    png|jpg|jpeg|webp|avif|bmp|gif)
        ;;
    *)
        log_err "Unsupported image format '.$EXT_LOWER' (supported: png, jpg, jpeg, webp, avif, bmp, gif)"
        exit 1
        ;;
esac

# Validate actual image file magic header (rejects non-image files with fake extensions)
validate_image_magic() {
    python3 - "$1" <<'PY'
import sys
from pathlib import Path

p = Path(sys.argv[1])
head = p.read_bytes()[:16]
if len(head) < 4:
    sys.exit(1)

valid = (
    head.startswith(b"\x89PNG\r\n\x1a\n")
    or head.startswith(b"\xff\xd8\xff")
    or (head[:4] == b"RIFF" and len(head) >= 12 and head[8:12] == b"WEBP")
    or head.startswith(b"GIF87a")
    or head.startswith(b"GIF89a")
    or head.startswith(b"BM")
    or (len(head) >= 12 and head[4:8] == b"ftyp" and head[8:12] in (b"avif", b"avis", b"mif1"))
)
sys.exit(0 if valid else 1)
PY
}

if ! validate_image_magic "$IMG_PATH"; then
    log_err "File header does not match a valid image format: $IMG_PATH"
    exit 1
fi

# Prevent overlapping Matugen/wallpaper runs from rapid clicks
mkdir -p -- "$THEME_DIR" "$STATE_DIR"
exec 9>"$LOCK_FILE"
if command -v flock >/dev/null 2>&1; then
    if ! flock -w 5 9; then
        log_err "Another wallpaper/theme update is already in progress."
        exit 1
    fi
fi

# Read previous state & compute current content hash
IMG_HASH="$(sha256sum -- "$IMG_PATH" | awk '{print $1}')"

read_prev_state() {
    python3 - "$THEME_STATE_JSON" "$COLORS_JSON" <<'PY'
import json, sys
from pathlib import Path

state_path = Path(sys.argv[1])
colors_path = Path(sys.argv[2])

prev_hash = ""
prev_path = ""
colors_valid = False

if state_path.is_file():
    try:
        data = json.loads(state_path.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            prev_hash = str(data.get("wallpaperSha256") or "")
            prev_path = str(data.get("wallpaperPath") or "")
    except Exception:
        pass

if colors_path.is_file():
    try:
        cdata = json.loads(colors_path.read_text(encoding="utf-8"))
        if isinstance(cdata, dict) and isinstance(cdata.get("colors"), dict):
            colors_valid = True
    except Exception:
        pass

print(prev_hash)
print(prev_path)
print("1" if colors_valid else "0")
PY
}

mapfile -t PREV_INFO < <(read_prev_state)
PREV_HASH="${PREV_INFO[0]:-}"
PREV_PATH="${PREV_INFO[1]:-}"
PREV_COLORS_VALID="${PREV_INFO[2]:-0}"

atomic_write_state() {
    local wp_path="$1"
    local wp_hash="$2"
    local backend_name="$3"
    local target_output="$4"
    python3 - "$THEME_STATE_JSON" "$SELECTED_WP_JSON" "$wp_path" "$wp_hash" "$backend_name" "$target_output" <<'PY'
import datetime as dt, json, os, sys, tempfile
from pathlib import Path

state_path, selected_path, wp_path, wp_hash, backend, target_output = sys.argv[1:7]
now_iso = dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

# Preserve existing per-monitor assignments when updating one output
monitors_map = {}
sel_file = Path(selected_path)
if sel_file.is_file():
    try:
        old = json.loads(sel_file.read_text(encoding="utf-8"))
        if isinstance(old, dict) and isinstance(old.get("monitors"), dict):
            for k, v in old["monitors"].items():
                if isinstance(k, str) and isinstance(v, str) and k.strip() and v.strip():
                    monitors_map[k.strip()] = v.strip()
    except Exception:
        pass

if target_output and target_output != "all":
    monitors_map[target_output] = wp_path
else:
    for k in list(monitors_map.keys()):
        monitors_map[k] = wp_path

def atomic_json(target: Path, payload: dict) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", suffix=".tmp", dir=str(target.parent))
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(payload, indent=2, ensure_ascii=False) + "\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_path, target)
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise

atomic_json(Path(state_path), {
    "schemaVersion": 1,
    "wallpaperPath": wp_path,
    "wallpaperSha256": wp_hash,
    "output": target_output or "all",
    "backend": backend,
    "updatedAt": now_iso,
})
atomic_json(sel_file, {
    "schemaVersion": 1,
    "path": wp_path,
    "output": target_output or "all",
    "monitors": monitors_map,
    "backend": backend,
    "appliedViaPhase6Script": True,
    "updatedAt": now_iso,
})
PY
}

# --- Step 1: Apply wallpaper using ONE backend only (awww) ---
BACKEND_USED="none"
apply_wallpaper_awww() {
    if ! command -v awww >/dev/null 2>&1; then
        log_err "Wallpaper backend 'awww' not found in PATH."
        return 1
    fi

    # Guard: never spawn awww-daemon alongside another wallpaper daemon
    for other in hyprpaper swww-daemon swaybg; do
        if pgrep -x "$other" >/dev/null 2>&1; then
            log_err "Conflicting wallpaper daemon '$other' is already running; refusing to start a second backend."
            return 1
        fi
    done

    if ! awww query >/dev/null 2>&1; then
        if ! command -v awww-daemon >/dev/null 2>&1; then
            log_err "awww-daemon is not running and 'awww-daemon' binary was not found."
            return 1
        fi
        # Launch awww-daemon in an independent systemd user scope (or setsid fallback)
        # with FD 9 (flock) closed so it NEVER inherits the lock and NEVER dies when
        # the calling script, terminal, or QML Process exits.
        if command -v systemd-run >/dev/null 2>&1 && systemctl --user is-system-running >/dev/null 2>&1; then
            systemd-run --user --collect --quiet --unit=arch-dotfiles-awww-daemon \
                --description="arch-dotfiles awww wallpaper daemon" \
                awww-daemon --format xrgb 9>&- >/dev/null 2>&1 || true
        else
            setsid -f awww-daemon --format xrgb </dev/null >/dev/null 2>&1 9>&-
        fi
        local waited=0
        while [[ $waited -lt 25 ]]; do
            if awww query >/dev/null 2>&1; then
                break
            fi
            sleep 0.1
            waited=$((waited + 1))
        done
        if ! awww query >/dev/null 2>&1; then
            log_err "awww-daemon failed to become ready."
            return 1
        fi
        # Brief settle so all connected Wayland outputs register with awww-daemon
        sleep 0.35
    fi

    # Apply to specific output (-o <OUTPUT>) or all outputs (-a) using verified awww 0.12.1 flags
    if [[ -n "$OUTPUT_TARGET" && "$OUTPUT_TARGET" != "all" ]]; then
        awww img -o "$OUTPUT_TARGET" --transition-type simple --transition-step 90 -- "$IMG_PATH"
    else
        awww img -a --transition-type simple --transition-step 90 -- "$IMG_PATH"
    fi
}

if [[ "$NO_WALLPAPER" -eq 0 ]]; then
    if [[ -z "$OUTPUT_TARGET" && "$IMG_HASH" == "$PREV_HASH" && "$IMG_PATH" == "$PREV_PATH" && "$FORCE" -eq 0 && "$PREV_COLORS_VALID" == "1" ]]; then
        log_info "Wallpaper unchanged (same path & SHA-256); skipping backend & Matugen."
        exit 0
    fi
    if ! apply_wallpaper_awww; then
        log_err "Failed to apply wallpaper via awww; preserving previous valid theme."
        exit 1
    fi
    BACKEND_USED="awww"
else
    BACKEND_USED="skipped"
fi

# --- Step 2: Deduplicate Matugen run when content hash is unchanged ---
if [[ "$FORCE" -eq 0 && "$IMG_HASH" == "$PREV_HASH" && "$PREV_COLORS_VALID" == "1" ]]; then
    atomic_write_state "$IMG_PATH" "$IMG_HASH" "$BACKEND_USED" "$OUTPUT_TARGET"
    log_info "Wallpaper content hash unchanged; skipping Matugen regeneration."
    exit 0
fi

# --- Step 3: Run Matugen 4.2.0 into isolated same-filesystem staging dir ---
if ! command -v matugen >/dev/null 2>&1; then
    log_err "Matugen binary not found; preserving previous valid theme."
    exit 1
fi

if [[ ! -f "$TPL_QUICKSHELL" || ! -f "$TPL_HYPRLAND" ]]; then
    log_err "Matugen template files missing under $MATUGEN_DIR/templates/"
    exit 1
fi

STAGE_DIR="$(mktemp -d "$THEME_DIR/.staging.XXXXXX")"
cleanup_stage() {
    rm -rf -- "$STAGE_DIR"
}
trap cleanup_stage EXIT

STAGE_CONFIG="$STAGE_DIR/config.toml"
STAGE_COLORS="$STAGE_DIR/colors.json"
STAGE_HYPR="$STAGE_DIR/hyprland-colors.lua"

# Build staging Matugen config pointing to canonical templates and staging outputs
python3 - "$STAGE_CONFIG" "$TPL_QUICKSHELL" "$STAGE_COLORS" "$TPL_HYPRLAND" "$STAGE_HYPR" <<'PY'
import json, sys
from pathlib import Path

cfg_path, tpl_qs, out_qs, tpl_hypr, out_hypr = sys.argv[1:6]
content = (
    "[config]\n"
    'fallback_color = "#C88A4B"\n\n'
    "[templates.quickshell]\n"
    f"input_path = {json.dumps(tpl_qs)}\n"
    f"output_path = {json.dumps(out_qs)}\n\n"
    "[templates.hyprland]\n"
    f"input_path = {json.dumps(tpl_hypr)}\n"
    f"output_path = {json.dumps(out_hypr)}\n"
)
Path(cfg_path).write_text(content, encoding="utf-8")
PY

if ! matugen image \
    -c "$STAGE_CONFIG" \
    -m light \
    -t "$SCHEME_TYPE" \
    --source-color-index 0 \
    --quiet \
    -- "$IMG_PATH"; then
    log_err "Matugen failed to generate palette; previous valid theme preserved."
    exit 1
fi

# Validate staged JSON palette & extract Hyprland runtime border values
validate_and_extract() {
    python3 - "$STAGE_COLORS" "$STAGE_HYPR" <<'PY'
import json, re, sys
from pathlib import Path

colors_path = Path(sys.argv[1])
hypr_path = Path(sys.argv[2])
hex_re = re.compile(r"^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$")

if not colors_path.is_file() or colors_path.stat().st_size == 0:
    sys.stderr.write("Missing or empty staged colors.json\n")
    sys.exit(1)

if not hypr_path.is_file() or hypr_path.stat().st_size == 0:
    sys.stderr.write("Missing or empty staged hyprland-colors.lua\n")
    sys.exit(1)

data = json.loads(colors_path.read_text(encoding="utf-8"))
if not isinstance(data, dict) or data.get("mode") not in ("cozy-light", "light", "dark"):
    sys.stderr.write("Generated theme is missing valid mode marker\n")
    sys.exit(1)

colors = data.get("colors")
required = (
    "background", "surface", "surfaceAlt", "text", "muted", "border",
    "accent", "accentContainer", "onAccent", "success", "warning", "danger"
)
if not isinstance(colors, dict):
    sys.stderr.write("Missing colors object in staged colors.json\n")
    sys.exit(1)

for key in required:
    val = colors.get(key)
    if not isinstance(val, str) or not hex_re.match(val):
        sys.stderr.write(f"Invalid hex color for key '{key}': {val!r}\n")
        sys.exit(1)

hypr = data.get("hyprland")
if not isinstance(hypr, dict):
    sys.stderr.write("Missing hyprland border definitions in staged colors.json\n")
    sys.exit(1)

active_b = str(hypr.get("activeBorder") or "").strip()
inactive_b = str(hypr.get("inactiveBorder") or "").strip()
if not active_b or not inactive_b or ";" in active_b or ";" in inactive_b or "\n" in active_b or "\n" in inactive_b:
    sys.stderr.write("Invalid Hyprland border color format\n")
    sys.exit(1)

print(active_b)
print(inactive_b)
PY
}

if ! mapfile -t HYPR_BORDERS < <(validate_and_extract); then
    log_err "Generated palette validation failed; previous valid theme preserved."
    exit 1
fi

if command -v luac >/dev/null 2>&1; then
    if ! luac -p "$STAGE_HYPR" >/dev/null 2>&1; then
        log_err "Generated hyprland-colors.lua failed Lua syntax check; previous valid theme preserved."
        exit 1
    fi
fi

ACTIVE_BORDER="${HYPR_BORDERS[0]}"
INACTIVE_BORDER="${HYPR_BORDERS[1]}"

# --- Step 4: Atomically promote staged theme files into XDG cache ---
mv -f -- "$STAGE_COLORS" "$COLORS_JSON"
mv -f -- "$STAGE_HYPR" "$HYPR_LUA"

atomic_write_state "$IMG_PATH" "$IMG_HASH" "$BACKEND_USED" "$OUTPUT_TARGET"

# Notify running Quickshell instance (handles initial file creation & atomic rename inode change)
if command -v quickshell >/dev/null 2>&1; then
    quickshell ipc -n call theme reload >/dev/null 2>&1 \
        || quickshell ipc -p "$REPO_ROOT/quickshell" -n call theme reload >/dev/null 2>&1 \
        || true
fi

# --- Step 5: Live Hyprland 0.57+ runtime border update (single batch call) ---
if [[ "$NO_HYPRLAND" -eq 0 && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
    if ! hyprctl --batch "keyword general:col.active_border ${ACTIVE_BORDER}; keyword general:col.inactive_border ${INACTIVE_BORDER}" >/dev/null 2>&1; then
        log_err "Runtime hyprctl border update returned non-zero (theme cache was updated)."
    fi
fi

log_info "Theme updated successfully (cache: $COLORS_JSON)"
