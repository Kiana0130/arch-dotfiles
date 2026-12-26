#!/usr/bin/env bash
# =============================================================================
# arch-dotfiles — Cozy Retro Planner Installer (Remote One-Liner & Local CLI)
# =============================================================================
# Remote Quick Install:
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/Kiana0130/arch-dotfiles/main/install.sh)"
#
# Local CLI (defaults to read-only --dry-run):
#   ./install.sh                        # Dry-run audit (read-only)
#   ./install.sh --interactive          # Guided interactive installer
#   ./install.sh --check-deps           # Audit dependencies (read-only)
#   ./install.sh --backup-conflicts --install all
#   ./install.sh --uninstall all
#
# Safety guarantees:
#   - Refuses to run as root/sudo.
#   - Never uses `stow --adopt` and never silently overwrites existing configs.
#   - Moves ONLY conflicting targets into timestamped backups before linking.
#   - Interactive mode asks explicit confirmation before package install or stow.
#   - Non-interactive CLI modes (--dry-run, --check-deps, --install, --uninstall)
#     never invoke sudo, pacman, or AUR helpers.

set -euo pipefail

DEFAULT_REPO_URL="${ARCH_DOTFILES_REPO:-https://github.com/Kiana0130/arch-dotfiles.git}"
DEFAULT_BRANCH="${ARCH_DOTFILES_BRANCH:-main}"
DEFAULT_CLONE_DIR="${ARCH_DOTFILES_DIR:-${HOME}/arch-dotfiles}"

# --- Terminal styling (auto-disabled when piped or NO_COLOR is set) ---
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_DIM=$'\033[2m'
    C_GOLD=$'\033[38;5;179m'
    C_BROWN=$'\033[38;5;137m'
    C_GREEN=$'\033[38;5;107m'
    C_YELLOW=$'\033[38;5;214m'
    C_RED=$'\033[38;5;167m'
else
    C_RESET="" C_BOLD="" C_DIM="" C_GOLD="" C_BROWN="" C_GREEN="" C_YELLOW="" C_RED=""
fi

log_info()  { printf '%s[INFO]%s %s\n' "${C_BROWN}" "${C_RESET}" "$*"; }
log_ok()    { printf '%s[OK]%s   %s\n' "${C_GREEN}${C_BOLD}" "${C_RESET}" "$*"; }
log_warn()  { printf '%s[WARN]%s %s\n' "${C_YELLOW}${C_BOLD}" "${C_RESET}" "$*"; }
log_err()   { printf '%s[ERR]%s  %s\n' "${C_RED}${C_BOLD}" "${C_RESET}" "$*" >&2; }

print_banner() {
    printf '%s' "${C_GOLD}${C_BOLD}"
    cat <<'EOF'
   ___           __        ____        __  _____ __
  / _ | _______ / /  ___  / __ \____  / /_/ __(_) /__ ___
 / __ |/ __/ __/ _ \/___// /_/ / __ \/ __/ _// / / -_|_-<
/_/ |_/_/  \__/_//_/    /_____/\____/\__/_/ /_/_/\__/___/
EOF
    printf '%s' "${C_RESET}"
    printf '%s  Cozy Retro Planner • Hyprland (Lua) + Quickshell (Qt6/QML)%s\n\n' "${C_DIM}" "${C_RESET}"
}

prompt_yn() {
    local prompt="$1"
    local default_ans="${2:-N}"
    local reply=""
    local suffix="[y/N]"
    [[ "${default_ans}" =~ ^[Yy]$ ]] && suffix="[Y/n]"

    if [[ ! -r /dev/tty ]]; then
        [[ "${default_ans}" =~ ^[Yy]$ ]]
        return
    fi

    printf '%s%s%s %s ' "${C_BOLD}" "${prompt}" "${C_RESET}" "${suffix}" >/dev/tty
    IFS= read -r reply </dev/tty || reply=""
    reply="${reply:-${default_ans}}"
    [[ "${reply}" =~ ^[Yy]$ ]]
}

prompt_input() {
    local prompt="$1"
    local default_val="$2"
    local reply=""

    if [[ ! -r /dev/tty ]]; then
        printf '%s' "${default_val}"
        return 0
    fi

    printf '%s%s%s [%s]: ' "${C_BOLD}" "${prompt}" "${C_RESET}" "${default_val}" >/dev/tty
    IFS= read -r reply </dev/tty || reply=""
    if [[ -z "${reply}" ]]; then
        printf '%s' "${default_val}"
    else
        printf '%s' "${reply}"
    fi
}

ACTUAL_BACKUP_DIR=""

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

if [[ "${EUID}" -eq 0 ]]; then
    log_err "Do not run install.sh as root/sudo. Dotfiles belong to your user account."
    exit 1
fi

# =============================================================================
# 0. Detect Remote One-Liner Execution (`bash -c "$(curl -fsSL ...)"`)
# =============================================================================
SCRIPT_SOURCE="${BASH_SOURCE[0]:-}"
REPO_DIR=""
IS_REMOTE=0

if [[ -n "${SCRIPT_SOURCE}" && -f "${SCRIPT_SOURCE}" ]]; then
    CANDIDATE_DIR="$(cd -- "$(dirname -- "${SCRIPT_SOURCE}")" && pwd -P)"
    if [[ -d "${CANDIDATE_DIR}/stow" && -d "${CANDIDATE_DIR}/hyprland" && -d "${CANDIDATE_DIR}/quickshell" ]]; then
        REPO_DIR="${CANDIDATE_DIR}"
    else
        IS_REMOTE=1
    fi
else
    IS_REMOTE=1
fi

bootstrap_remote() {
    print_banner
    log_info "Remote bootstrap mode detected."

    if [[ ! -f /etc/arch-release ]]; then
        log_warn "This system does not appear to be Arch Linux (/etc/arch-release not found)."
        if ! prompt_yn "Continue anyway?" "N"; then
            log_info "Aborted by user."
            exit 0
        fi
    fi

    if ! command -v git >/dev/null 2>&1; then
        log_err "git is required to clone arch-dotfiles."
        if command -v pacman >/dev/null 2>&1 && prompt_yn "Install git now via sudo pacman -S --needed git?" "Y"; then
            sudo pacman -S --needed git
        else
            log_err "Please install git first (sudo pacman -S git) and re-run this command."
            exit 1
        fi
    fi

    local clone_dir="${DEFAULT_CLONE_DIR}"
    if [[ $# -eq 0 ]]; then
        clone_dir="$(prompt_input "Install directory for arch-dotfiles" "${DEFAULT_CLONE_DIR}")"
        clone_dir="${clone_dir/#\~/${HOME}}"
    fi

    if [[ -d "${clone_dir}/.git" ]]; then
        log_info "Existing repository found at: ${clone_dir}"
        if git -C "${clone_dir}" diff --quiet && git -C "${clone_dir}" diff --cached --quiet; then
            if prompt_yn "Pull latest updates from '${DEFAULT_BRANCH}' (fast-forward only)?" "Y"; then
                git -C "${clone_dir}" pull --ff-only origin "${DEFAULT_BRANCH}"
                log_ok "Repository updated."
            fi
        else
            log_warn "Local uncommitted changes detected in ${clone_dir}; skipping git pull."
        fi
    elif [[ -e "${clone_dir}" ]]; then
        log_err "Target path already exists and is not a git repository: ${clone_dir}"
        log_err "Set ARCH_DOTFILES_DIR=/path/to/new-dir or choose another directory."
        exit 1
    else
        log_info "Cloning ${DEFAULT_REPO_URL} (${DEFAULT_BRANCH}) -> ${clone_dir}..."
        mkdir -p -- "$(dirname -- "${clone_dir}")"
        git clone --branch "${DEFAULT_BRANCH}" "${DEFAULT_REPO_URL}" "${clone_dir}"
        log_ok "Cloned repository to: ${clone_dir}"
    fi

    echo
    if [[ $# -gt 0 ]]; then
        exec bash "${clone_dir}/install.sh" "$@"
    else
        exec bash "${clone_dir}/install.sh" --interactive
    fi
}

if [[ "${IS_REMOTE}" -eq 1 ]]; then
    bootstrap_remote "$@"
fi

# =============================================================================
# Local Repository Mode
# =============================================================================
STOW_DIR="${REPO_DIR}/stow"
TARGET_DIR="${HOME}"
CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME}/.config}"
STATE_HOME="${XDG_STATE_HOME:-${HOME}/.local/state}"
BACKUP_ROOT="${STATE_HOME}/arch-dotfiles/backups"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

MODE="dry-run"
DO_BACKUP=0
REQUESTED_PACKAGES=()

declare -A PKG_TARGET=(
    [hyprland]="hypr"
    [quickshell]="quickshell"
    [matugen]="matugen"
)

ALL_PACKAGES=(hyprland quickshell matugen)

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS] [PACKAGE...]

One-liner remote install (clones repo and launches guided wizard):
  bash -c "$(curl -fsSL https://raw.githubusercontent.com/Kiana0130/arch-dotfiles/main/install.sh)"

Local CLI defaults to --dry-run with all packages (hyprland quickshell matugen).

Options:
  -i, --interactive    Guided interactive setup (check/install packages, backup conflicts, deploy).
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

Environment overrides (remote mode):
  ARCH_DOTFILES_DIR    Clone destination (default: ~/arch-dotfiles)
  ARCH_DOTFILES_REPO   Git repository URL
  ARCH_DOTFILES_BRANCH Git branch (default: main)

Examples:
  ./install.sh
  ./install.sh --interactive
  ./install.sh --check-deps
  ./install.sh --backup-conflicts --install all
  ./install.sh --install hyprland quickshell
  ./install.sh --uninstall all
EOF
}

read_manifest_packages() {
    local manifest="$1"
    [[ -f "${manifest}" ]] || return 0
    sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "${manifest}" | awk 'NF > 0 { print $1 }'
}

check_dependencies() {
    log_info "Checking core & optional runtime dependencies (read-only)..."
    local core_bins=(stow Hyprland quickshell matugen python3 foot)
    local opt_bins=(awww awww-daemon easyeffects nmcli bluetoothctl wpctl brightnessctl notify-send wl-copy wl-paste cliphist xdg-open grim slurp playerctl hyprlock)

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

install_missing_packages_interactive() {
    if ! command -v pacman >/dev/null 2>&1; then
        log_warn "pacman not found; skipping automatic package installation."
        return 0
    fi

    local installed_set
    installed_set="$(pacman -Qq 2>/dev/null || true)"

    local core_missing=()
    local opt_missing=()
    local pkg

    while IFS= read -r pkg; do
        [[ -z "${pkg}" ]] && continue
        if ! grep -qxF -- "${pkg}" <<<"${installed_set}"; then
            core_missing+=("${pkg}")
        fi
    done < <(
        read_manifest_packages "${REPO_DIR}/packages/base.txt"
        read_manifest_packages "${REPO_DIR}/packages/desktop.txt"
    )

    while IFS= read -r pkg; do
        [[ -z "${pkg}" ]] && continue
        if ! grep -qxF -- "${pkg}" <<<"${installed_set}"; then
            opt_missing+=("${pkg}")
        fi
    done < <(read_manifest_packages "${REPO_DIR}/packages/optional.txt")

    local to_install=()

    if [[ "${#core_missing[@]}" -eq 0 ]]; then
        log_ok "All required packages (base.txt + desktop.txt) are already installed."
    else
        log_warn "Missing required packages (${#core_missing[@]}): ${core_missing[*]}"
        if prompt_yn "Install missing required packages?" "Y"; then
            to_install+=("${core_missing[@]}")
        fi
    fi

    if [[ "${#opt_missing[@]}" -eq 0 ]]; then
        log_ok "All optional packages (optional.txt) are already installed."
    else
        log_info "Optional packages not installed (${#opt_missing[@]}): ${opt_missing[*]}"
        if prompt_yn "Also install optional packages (awww, easyeffects, cliphist, hyprlock, etc.)?" "N"; then
            to_install+=("${opt_missing[@]}")
        fi
    fi

    if [[ "${#to_install[@]}" -eq 0 ]]; then
        return 0
    fi

    # Separate official Arch repo packages from AUR packages
    local repo_pkgs=()
    local aur_pkgs=()
    for pkg in "${to_install[@]}"; do
        if pacman -Si -- "${pkg}" >/dev/null 2>&1; then
            repo_pkgs+=("${pkg}")
        else
            aur_pkgs+=("${pkg}")
        fi
    done

    if [[ "${#repo_pkgs[@]}" -gt 0 ]]; then
        log_info "Installing official repository packages via pacman: ${repo_pkgs[*]}"
        sudo pacman -S --needed "${repo_pkgs[@]}"
        log_ok "Official packages installed."
    fi

    if [[ "${#aur_pkgs[@]}" -gt 0 ]]; then
        local aur_helper=""
        if command -v yay >/dev/null 2>&1; then
            aur_helper="yay"
        elif command -v paru >/dev/null 2>&1; then
            aur_helper="paru"
        fi

        if [[ -n "${aur_helper}" ]]; then
            log_info "Installing AUR packages via ${aur_helper}: ${aur_pkgs[*]}"
            "${aur_helper}" -S --needed "${aur_pkgs[@]}"
            log_ok "AUR packages installed."
        else
            log_warn "No AUR helper (yay/paru) detected for AUR packages: ${aur_pkgs[*]}"
            log_info "Install them manually with yay or paru after setup completes."
        fi
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -i|--interactive)
            MODE="interactive"
            ;;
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

if [[ "${MODE}" == "interactive" ]]; then
    print_banner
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

check_repo_structure

# Interactive package installation step (before Stow conflict check)
if [[ "${MODE}" == "interactive" ]]; then
    echo
    install_missing_packages_interactive
    echo
fi

run_stow() {
    LC_ALL=C.UTF-8 stow "$@"
}

# 2. Check Stow & core dependency availability
HAS_STOW=0
if command -v stow >/dev/null 2>&1; then
    HAS_STOW=1
    log_ok "GNU Stow found: $(run_stow --version | head -n 1)"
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

if [[ "${CONFIG_HOME}" != "${HOME}/.config" ]]; then
    if [[ "${MODE}" == "dry-run" ]]; then
        log_warn "XDG_CONFIG_HOME (${CONFIG_HOME}) differs from ${HOME}/.config."
        log_warn "Stow packages map to .config/; --install, --backup-conflicts, --interactive, and --uninstall will refuse to run."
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
        run_stow --delete --no-folding --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"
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
        if run_stow --simulate --restow --no-folding --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"; then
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

if [[ "${MODE}" == "interactive" ]]; then
    if [[ "${HAS_STOW}" -ne 1 ]]; then
        log_err "Cannot deploy symlinks because GNU Stow ('stow') is not installed."
        log_info "Install stow (sudo pacman -S stow) and re-run: ${REPO_DIR}/install.sh --interactive"
        exit 1
    fi

    if [[ "${#CONFLICTS[@]}" -gt 0 ]]; then
        log_warn "Existing config conflicts detected for: ${CONFLICTS[*]}"
        log_info "Conflicting entries will be moved (NOT deleted) to: ${BACKUP_ROOT}/${TIMESTAMP}/"
        if ! prompt_yn "Back up conflicting configs and deploy arch-dotfiles via GNU Stow?" "Y"; then
            log_info "Skipped deployment. No files were modified."
            exit 0
        fi
        DO_BACKUP=1
    else
        if ! prompt_yn "Deploy arch-dotfiles symlinks (${PACKAGES[*]}) via GNU Stow now?" "Y"; then
            log_info "Skipped deployment. No files were modified."
            exit 0
        fi
    fi
    MODE="install"
    echo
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
    run_stow --restow --no-folding --verbose=1 --dir="${STOW_DIR}" --target="${TARGET_DIR}" "${pkg}"
    log_ok "Deployed: ${pkg}"
done

echo
log_ok "Deployment complete."
echo
echo "Next steps (run manually when ready):"
echo "  1. Verify symlinks : ls -la ~/.config/hypr ~/.config/quickshell ~/.config/matugen"
echo "  2. Verify Hyprland : Hyprland --verify-config -c ~/.config/hypr/hyprland.lua"
echo "  3. Reload Hyprland : hyprctl reload"
echo "  4. Start Quickshell: pkill -x quickshell 2>/dev/null || true; systemd-run --user --collect --quiet --unit=arch-dotfiles-quickshell --setenv=QT_QUICK_BACKEND=software quickshell -n"
echo "  5. Apply wallpaper : ${REPO_DIR}/scripts/set-wallpaper.sh ${REPO_DIR}/quickshell/assets/cozy-retro/komorebi-parchment-desk.png"
echo
echo "Rollback instructions:"
echo "  - Remove symlinks  : ${REPO_DIR}/install.sh --uninstall ${PACKAGES[*]}"
if [[ -n "${ACTUAL_BACKUP_DIR}" ]]; then
    echo "  - Restore backup   : mv \"${ACTUAL_BACKUP_DIR}/.config/<name>\" \"${TARGET_DIR}/.config/<name>\""
else
    echo "  - Restore backup   : ls \"${BACKUP_ROOT}/\""
fi
