#!/usr/bin/env bash
# =============================================================================
# arch-dotfiles — Portable & Safe GNU Stow Installer
# =============================================================================
# Safety guarantees:
#   - Default mode is --dry-run (makes ZERO changes to $HOME or the system).
#   - Never runs sudo, never installs/removes packages, never uses stow --adopt.
#   - Never silently overwrites existing files or directories.
#   - Backs up ONLY conflicting targets (e.g. ~/.config/hypr) into a timestamped
#     directory preserving relative paths.
#   - Idempotent: re-running when already linked makes no harmful changes.
#   - Portable: resolves paths strictly relative to this script's location.
#   - Never deletes personal data, stops services, changes wallpaper, or restarts
#     Hyprland/Quickshell automatically.

set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
STOW_DIR="${REPO_DIR}/stow"
TARGET_DIR="${HOME}"
CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME}/.config}"
STATE_HOME="${XDG_STATE_HOME:-${HOME}/.local/state}"
BACKUP_ROOT="${STATE_HOME}/arch-dotfiles/backups"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

MODE="dry-run"
DO_BACKUP=0
REQUESTED_PACKAGES=()
ACTUAL_BACKUP_DIR=""

# Map Stow package name -> target path relative to $HOME/.config
declare -A PKG_TARGET=(
    [hyprland]="hypr"
    [quickshell]="quickshell"
    [matugen]="matugen"
)

ALL_PACKAGES=(hyprland quickshell matugen)

log_info()  { printf '[INFO] %s\n' "$*"; }
log_ok()    { printf '[OK]   %s\n' "$*"; }
log_warn()  { printf '[WARN] %s\n' "$*"; }
log_err()   { printf '[ERR]  %s\n' "$*" >&2; }

on_error() {
    local exit_code=$?
    local line_no=$1
    log_err "Installer aborted unexpectedly (exit ${exit_code} at line ${line_no})."
    if [[ -n "${ACTUAL_BACKUP_DIR}" && -d "${ACTUAL_BACKUP_DIR}" ]]; then
        log_err "Any targets moved before failure remain safely preserved in: ${ACTUAL_BACKUP_DIR}"
    fi
    exit "${exit_code}"
}
trap 'on_error $LINENO' ERR

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS] [PACKAGE...]

Safe GNU Stow deployment tool for arch-dotfiles (Cozy Retro Planner).
Defaults to --dry-run with all packages (hyprland quickshell matugen).

Options:
  --dry-run            Audit repo, dependencies, symlinks, conflicts, and Stow plan (default).
  --check-deps         Check required and optional runtime dependencies (read-only).
  --backup-conflicts   Move ONLY conflicting target(s) into a timestamped backup directory.
  --install            Deploy selected package(s) via GNU Stow (refuses unresolved conflicts).
  --uninstall          Remove deployed GNU Stow symlink(s) without deleting personal data.
  -h, --help           Show this help message.

Packages (default: all):
  hyprland             Hyprland 0.57+ Lua configuration (-> ~/.config/hypr)
  quickshell           Quickshell 0.3.2+ Cozy Retro shell (-> ~/.config/quickshell)
  matugen              Matugen 4.2.0+ dynamic theme templates (-> ~/.config/matugen)
  all                  All three packages above (hyprland quickshell matugen)

Examples:
  ./install.sh
  ./install.sh --check-deps
  ./install.sh --dry-run all
  ./install.sh --backup-conflicts all
  ./install.sh --backup-conflicts --install all
  ./install.sh --install hyprland quickshell
  ./install.sh --uninstall all

Safety guarantees:
  - Never invokes sudo, pacman, or yay.
  - Never uses `stow --adopt` and never overwrites files without --backup-conflicts.
  - Backups are stored at: ${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/backups/<timestamp>/
  - Personal data in ${XDG_DATA_HOME:-$HOME/.local/share}/arch-dotfiles/ is never deleted.
  - Does not restart Hyprland/Quickshell or modify active wallpapers automatically.
EOF
}

check_dependencies() {
    log_info "Checking core & optional runtime dependencies (read-only)..."
    local core_bins=(stow Hyprland quickshell matugen python3 foot)
    local opt_bins=(awww awww-daemon easyeffects cava nmcli bluetoothctl wpctl brightnessctl notify-send wl-copy xdg-open grim slurp playerctl hyprlock)

    local missing_core=0
    for bin in "${core_bins[@]}"; do
        if command -v "${bin}" >/dev/null 2>&1; then
            log_ok "Core tool found     : ${bin} ($(command -v "${bin}"))"
        else
            log_warn "Core tool missing   : ${bin}"
            missing_core=$((missing_core + 1))
        fi
    done

    local missing_opt=0
    for bin in "${opt_bins[@]}"; do
        if command -v "${bin}" >/dev/null 2>&1; then
            log_ok "Optional tool found : ${bin}"
        else
            log_info "Optional missing    : ${bin} (feature degrades gracefully)"
            missing_opt=$((missing_opt + 1))
        fi
    done

    echo
    log_info "Dependency summary: ${missing_core} core missing, ${missing_opt} optional missing."
    log_info "Package manifests are available under: ${REPO_DIR}/packages/"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)
            MODE="dry-run"
            DO_BACKUP=0
            ;;
        --check-deps)
            MODE="check-deps"
            ;;
        --backup-conflicts)
            DO_BACKUP=1
            if [[ "${MODE}" == "dry-run" ]]; then
                MODE="backup-only"
            fi
            ;;
        --install)
            MODE="install"
            ;;
        --uninstall)
            MODE="uninstall"
            DO_BACKUP=0
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        hyprland|quickshell|matugen|all)
            REQUESTED_PACKAGES+=("$1")
            ;;
        *)
            log_err "Unknown argument: $1"
            usage >&2
            exit 2
            ;;
    esac
    shift
done

if [[ "${EUID}" -eq 0 ]]; then
    log_err "Do not run install.sh as root/sudo. Dotfiles belong to your user account."
    exit 1
fi

if [[ "${MODE}" == "check-deps" ]]; then
    check_dependencies
    exit 0
fi

if [[ "${#REQUESTED_PACKAGES[@]}" -eq 0 ]]; then
    PACKAGES=("${ALL_PACKAGES[@]}")
else
    PACKAGES=()
    declare -A SEEN_PKG=()
    for pkg in "${REQUESTED_PACKAGES[@]}"; do
        if [[ "${pkg}" == "all" ]]; then
            PACKAGES=("${ALL_PACKAGES[@]}")
            break
        fi
        if [[ -z "${SEEN_PKG[${pkg}]+x}" ]]; then
            SEEN_PKG["${pkg}"]=1
            PACKAGES+=("${pkg}")
        fi
    done
fi

log_info "Repository : ${REPO_DIR}"
log_info "Target HOME: ${TARGET_DIR}"
log_info "Config HOME: ${CONFIG_HOME}"
log_info "Mode       : ${MODE}$([[ "${DO_BACKUP}" -eq 1 ]] && printf ' (+backup-conflicts)')"
log_info "Packages   : ${PACKAGES[*]}"
echo

# 1. Verify repository structure & canonical Stow symlinks
check_repo_structure() {
    local ok=1
    for dir in hyprland quickshell matugen scripts packages stow; do
        if [[ ! -d "${REPO_DIR}/${dir}" ]]; then
            log_err "Missing directory: ${REPO_DIR}/${dir}"
            ok=0
        fi
    done

    for pkg in "${PACKAGES[@]}"; do
        local pkg_link="${STOW_DIR}/${pkg}/.config/${PKG_TARGET[${pkg}]}"
        if [[ ! -L "${pkg_link}" ]]; then
            log_err "Expected relative symlink missing: ${pkg_link}"
            ok=0
        elif [[ ! -e "${pkg_link}" ]]; then
            log_err "Broken symlink in stow package: ${pkg_link} -> $(readlink "${pkg_link}")"
            ok=0
        else
            local target_raw
            target_raw="$(readlink "${pkg_link}")"
            if [[ "${target_raw}" == /* ]]; then
                log_warn "Symlink is absolute (expected relative): ${pkg_link} -> ${target_raw}"
            else
                log_ok "Stow symlink valid: stow/${pkg}/.config/${PKG_TARGET[${pkg}]} -> ${target_raw}"
            fi
        fi
    done

    if [[ "${ok}" -ne 1 ]]; then
        log_err "Repository structure check failed."
        exit 1
    fi
}

# 2. Check Stow & core dependency availability
HAS_STOW=0
if command -v stow >/dev/null 2>&1; then
    HAS_STOW=1
    log_ok "GNU Stow found: $(stow --version | head -n 1)"
else
    log_warn "GNU Stow is NOT installed (install package 'stow' from Arch extra repo)."
    log_warn "stow --simulate will be skipped."
fi

for core_cmd in Hyprland quickshell matugen python3; do
    if command -v "${core_cmd}" >/dev/null 2>&1; then
        log_ok "Runtime dependency found: ${core_cmd}"
    else
        log_warn "Runtime dependency missing: ${core_cmd} (see packages/desktop.txt)"
    fi
done

check_repo_structure

if [[ "${CONFIG_HOME}" != "${HOME}/.config" ]]; then
    if [[ "${MODE}" == "dry-run" ]]; then
        log_warn "XDG_CONFIG_HOME (${CONFIG_HOME}) differs from ${HOME}/.config."
        log_warn "Stow packages map to .config/; --install, --backup-conflicts, and --uninstall will refuse to run."
    else
        log_err "XDG_CONFIG_HOME (${CONFIG_HOME}) differs from ${HOME}/.config."
        log_err "Refusing --${MODE} because Stow packages currently map to .config/."
        exit 1
    fi
fi

echo

# 3. Inspect target conflicts (idempotent detection)
CONFLICTS=()
ALREADY_LINKED=()
READY_TO_LINK=()

for pkg in "${PACKAGES[@]}"; do
    rel_target=".config/${PKG_TARGET[${pkg}]}"
    abs_target="${TARGET_DIR}/${rel_target}"
    expected_src="${STOW_DIR}/${pkg}/${rel_target}"

    if [[ -L "${abs_target}" ]]; then
        resolved_target="$(readlink -f -- "${abs_target}" || true)"
        resolved_expected="$(readlink -f -- "${expected_src}" || true)"
        if [[ -n "${resolved_target}" && "${resolved_target}" == "${resolved_expected}" ]]; then
            log_ok "Already linked: ${abs_target} -> $(readlink "${abs_target}")"
            ALREADY_LINKED+=("${pkg}")
        else
            log_warn "Conflict (different symlink): ${abs_target} -> $(readlink "${abs_target}")"
            CONFLICTS+=("${pkg}")
        fi
    elif [[ -e "${abs_target}" ]]; then
        log_warn "Conflict (existing file/directory): ${abs_target}"
        CONFLICTS+=("${pkg}")
    else
        log_info "Clean target (no conflict): ${abs_target}"
        READY_TO_LINK+=("${pkg}")
    fi
done

echo

# 4. Handle --uninstall cleanly (only removes Stow symlinks belonging to this repo)
if [[ "${MODE}" == "uninstall" ]]; then
    if [[ "${HAS_STOW}" -ne 1 ]]; then
        log_err "Cannot run --uninstall because GNU Stow is not installed."
        exit 1
    fi
    if [[ "${#ALREADY_LINKED[@]}" -eq 0 ]]; then
        log_info "No symlinks from this repository are currently deployed for: ${PACKAGES[*]}"
        exit 0
    fi
    for pkg in "${ALREADY_LINKED[@]}"; do
        log_info "Removing GNU Stow symlink for package '${pkg}'..."
        stow --delete --no-folding --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"
        log_ok "Uninstalled symlink: ${pkg}"
    done
    echo
    log_ok "Uninstall complete. Personal data under ${XDG_DATA_HOME:-${HOME}/.local/share}/arch-dotfiles/ and backups under ${BACKUP_ROOT}/ were NOT modified."
    exit 0
fi

# 5. Run Stow simulation if Stow is available
if [[ "${HAS_STOW}" -eq 1 ]]; then
    log_info "Running GNU Stow simulation (read-only)..."
    for pkg in "${PACKAGES[@]}"; do
        if [[ " ${CONFLICTS[*]} " == *" ${pkg} "* ]]; then
            log_info "Skipping stow --simulate for conflicting package '${pkg}' (protected until backed up)."
            continue
        fi
        if stow --simulate --restow --no-folding --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"; then
            log_ok "stow --simulate passed for package: ${pkg}"
        else
            log_err "stow --simulate reported issues for package: ${pkg}"
            exit 1
        fi
    done
else
    log_info "Stow simulation skipped (stow binary not found)."
fi

echo

# 6. Execute requested mode
if [[ "${MODE}" == "dry-run" ]]; then
    log_info "Dry-run complete. No files were created, moved, or modified."
    if [[ "${#CONFLICTS[@]}" -gt 0 ]]; then
        log_info "Conflicts detected for: ${CONFLICTS[*]}"
        log_info "Next step: ./install.sh --backup-conflicts --install ${PACKAGES[*]}"
    elif [[ "${#READY_TO_LINK[@]}" -gt 0 ]]; then
        log_info "Ready to deploy: ./install.sh --install ${PACKAGES[*]}"
    else
        log_ok "All selected packages are already linked cleanly."
    fi
    exit 0
fi

# Abort BEFORE any filesystem changes if --install is requested without Stow
if [[ "${MODE}" == "install" && "${HAS_STOW}" -ne 1 ]]; then
    log_err "Cannot run --install because GNU Stow is not installed."
    log_err "Install 'stow' manually (e.g. pacman -S stow) and retry."
    exit 1
fi

# Backup ONLY conflicting targets when explicitly requested
if [[ "${DO_BACKUP}" -eq 1 && "${#CONFLICTS[@]}" -gt 0 ]]; then
    BACKUP_DIR="${BACKUP_ROOT}/${TIMESTAMP}"
    if [[ -e "${BACKUP_DIR}" ]]; then
        suffix=1
        while [[ -e "${BACKUP_ROOT}/${TIMESTAMP}-${suffix}" ]]; do
            ((suffix++))
        done
        BACKUP_DIR="${BACKUP_ROOT}/${TIMESTAMP}-${suffix}"
    fi
    ACTUAL_BACKUP_DIR="${BACKUP_DIR}"
    mkdir -p -- "${BACKUP_DIR}"
    log_info "Backing up conflicting target(s) to: ${BACKUP_DIR}"

    for pkg in "${CONFLICTS[@]}"; do
        rel_target=".config/${PKG_TARGET[${pkg}]}"
        abs_target="${TARGET_DIR}/${rel_target}"
        dest_parent="${BACKUP_DIR}/$(dirname -- "${rel_target}")"
        mkdir -p -- "${dest_parent}"
        mv -- "${abs_target}" "${BACKUP_DIR}/${rel_target}"
        log_ok "Backed up: ${abs_target} -> ${BACKUP_DIR}/${rel_target}"
    done

    CONFLICTS=()
    echo
fi

if [[ "${MODE}" == "backup-only" ]]; then
    log_info "Backup step complete."
    if [[ -n "${ACTUAL_BACKUP_DIR}" ]]; then
        log_info "Backup location: ${ACTUAL_BACKUP_DIR}"
    else
        log_info "No conflicting targets needed backup."
    fi
    log_info "Run './install.sh --install ${PACKAGES[*]}' to deploy."
    exit 0
fi

# Install mode
if [[ "${#CONFLICTS[@]}" -gt 0 ]]; then
    log_err "Refusing to overwrite existing target(s) for package(s): ${CONFLICTS[*]}"
    log_err "Re-run with --backup-conflicts to move only conflicting target(s) into a timestamped backup."
    exit 1
fi

mkdir -p -- "${TARGET_DIR}/.config"

for pkg in "${PACKAGES[@]}"; do
    log_info "Deploying package '${pkg}' via GNU Stow..."
    stow --restow --no-folding --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"
    log_ok "Deployed: ${pkg}"
done

echo
log_ok "Deployment complete."
echo "Next steps (run manually when ready):"
echo "  1. Verify symlinks : ls -la ~/.config/hypr ~/.config/quickshell ~/.config/matugen"
echo "  2. Reload Hyprland : hyprctl reload"
echo "  3. Restart shell   : pkill -x quickshell; systemd-run --user --collect --quiet --unit=arch-dotfiles-quickshell --setenv=QT_QUICK_BACKEND=software quickshell -n"
echo "Rollback instructions:"
echo "  - Remove symlinks  : ./install.sh --uninstall ${PACKAGES[*]}"
if [[ -n "${ACTUAL_BACKUP_DIR}" ]]; then
    echo "  - Restore backup   : mv \"${ACTUAL_BACKUP_DIR}/.config/<name>\" \"${TARGET_DIR}/.config/<name>\""
else
    echo "  - Restore backup   : ls \"${BACKUP_ROOT}/\""
fi
