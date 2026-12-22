#!/usr/bin/env bash
# =============================================================================
# arch-dotfiles — Safe Deployment Script (Phase 2 Foundation)
# =============================================================================
# Safety guarantees:
#   - Default mode is --dry-run (makes ZERO changes to $HOME or the system).
#   - Never runs sudo, never installs/removes packages, never uses stow --adopt.
#   - Never silently overwrites existing files or directories.
#   - Backs up ONLY conflicting targets (e.g. ~/.config/hypr), timestamped.
#   - Idempotent: re-running when already linked makes no harmful changes.

set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
STOW_DIR="${REPO_DIR}/stow"
TARGET_DIR="${HOME}"
CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME}/.config}"
STATE_HOME="${XDG_STATE_HOME:-${HOME}/.local/state}"
BACKUP_ROOT="${STATE_HOME}/arch-dotfiles/backups"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

MODE="dry-run"
DO_BACKUP=0
REQUESTED_PACKAGES=()

# Map Stow package name -> target path relative to $CONFIG_HOME
declare -A PKG_TARGET=(
    [hyprland]="hypr"
    [quickshell]="quickshell"
    [matugen]="matugen"
)

ALL_PACKAGES=(hyprland quickshell matugen)

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS] [PACKAGE...]

Options:
  --dry-run            Audit environment, symlinks, conflicts, and Stow plan (default).
  --backup-conflicts   Move only conflicting target(s) into a timestamped backup directory.
  --install            Deploy selected package(s) via GNU Stow (refuses unresolved conflicts).
  -h, --help           Show this help message.

Packages:
  hyprland   (default in Phase 2)
  quickshell (skeleton only until Phase 3)
  matugen    (skeleton only until Phase 6)
  all        (hyprland quickshell matugen)

Examples:
  ./install.sh
  ./install.sh --dry-run hyprland
  ./install.sh --backup-conflicts hyprland
  ./install.sh --backup-conflicts --install hyprland

Notes:
  - This script never runs sudo or installs packages.
  - Backups are stored under: ${XDG_STATE_HOME:-$HOME/.local/state}/arch-dotfiles/backups/<timestamp>/
  - When XDG_CONFIG_HOME differs from ~/.config, set TARGET accordingly or use Stow manually.
EOF
}

log_info()  { printf '[INFO] %s\n' "$*"; }
log_ok()    { printf '[OK]   %s\n' "$*"; }
log_warn()  { printf '[WARN] %s\n' "$*"; }
log_err()   { printf '[ERR]  %s\n' "$*" >&2; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)
            MODE="dry-run"
            DO_BACKUP=0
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

if [[ "${#REQUESTED_PACKAGES[@]}" -eq 0 ]]; then
    PACKAGES=(hyprland)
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

# 2. Check Stow availability
HAS_STOW=0
if command -v stow >/dev/null 2>&1; then
    HAS_STOW=1
    log_ok "GNU Stow found: $(stow --version | head -n 1)"
else
    log_warn "GNU Stow is NOT installed (package: stow in official Arch 'extra' repo)."
    log_warn "stow --simulate will be skipped (NOT TESTED)."
fi

check_repo_structure

if [[ "${CONFIG_HOME}" != "${HOME}/.config" ]]; then
    if [[ "${MODE}" == "dry-run" ]]; then
        log_warn "XDG_CONFIG_HOME (${CONFIG_HOME}) differs from ${HOME}/.config."
        log_warn "Stow packages currently map to .config/; --install and --backup-conflicts will refuse to run."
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

# 4. Run Stow simulation if Stow is available
if [[ "${HAS_STOW}" -eq 1 ]]; then
    log_info "Running GNU Stow simulation (read-only)..."
    for pkg in "${PACKAGES[@]}"; do
        if [[ " ${CONFLICTS[*]} " == *" ${pkg} "* ]]; then
            log_info "Skipping stow --simulate for conflicting package '${pkg}' (would be blocked safely)."
            continue
        fi
        if stow --simulate --restow --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"; then
            log_ok "stow --simulate passed for package: ${pkg}"
        else
            log_err "stow --simulate reported issues for package: ${pkg}"
            exit 1
        fi
    done
else
    log_info "Stow simulation status: NOT TESTED (stow binary not found)."
fi

echo

# 5. Execute requested mode
if [[ "${MODE}" == "dry-run" ]]; then
    log_info "Dry-run complete. No files were created, moved, or modified."
    if [[ "${#CONFLICTS[@]}" -gt 0 ]]; then
        log_info "Conflicts detected for: ${CONFLICTS[*]}"
        log_info "To back up ONLY conflicting target(s) later: ./install.sh --backup-conflicts ${CONFLICTS[*]}"
    fi
    exit 0
fi

# Abort BEFORE any filesystem changes if --install is requested without Stow
if [[ "${MODE}" == "install" && "${HAS_STOW}" -ne 1 ]]; then
    log_err "Cannot run --install because GNU Stow is not installed."
    log_err "Install 'stow' manually (e.g. pacman -S stow) and retry."
    exit 1
fi

ACTUAL_BACKUP_DIR=""

# Backup only conflicting targets when explicitly requested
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
    stow --restow --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"
    log_ok "Deployed: ${pkg}"
done

echo
log_ok "Deployment complete."
echo "Rollback instructions:"
echo "  1. Remove symlinks: stow --delete --dir=\"${STOW_DIR}\" --target=\"${TARGET_DIR}\" ${PACKAGES[*]}"
if [[ -n "${ACTUAL_BACKUP_DIR}" ]]; then
    echo "  2. Restore backup from: ${ACTUAL_BACKUP_DIR}/.config/<name> -> ${TARGET_DIR}/.config/<name>"
else
    echo "  2. Restore any previous backup from: ${BACKUP_ROOT}/<timestamp>/.config/<name> -> ${TARGET_DIR}/.config/<name>"
fi
