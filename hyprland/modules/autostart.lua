-- =============================================================================
-- modules/autostart.lua — Essential Startup Processes Only
-- =============================================================================
-- Starts only the single unified shell (Quickshell), single wallpaper backend
-- (awww-daemon), and one-shot per-monitor wallpaper restoration, each guarded
-- so duplicates are never launched.
-- Deliberately does NOT start waybar, swaync, dunst, mako, or legacy shells.

local function resolve_restore_script()
    local source = debug.getinfo(1, "S").source
    if source and source:sub(1, 1) == "@" then
        local mod_dir = source:sub(2):match("^(.*)/[^/]+$") or "."
        local repo_candidate = mod_dir .. "/../../scripts/restore-wallpapers.sh"
        local fh = io.open(repo_candidate, "r")
        if fh then
            fh:close()
            return repo_candidate
        end
    end
    local home = os.getenv("HOME") or ""
    return home .. "/Projects/arch-dotfiles/scripts/restore-wallpapers.sh"
end

hl.on("hyprland.start", function()
    -- Single wallpaper backend (awww-daemon) in its own systemd user scope
    hl.exec_cmd("sh -c 'pgrep -x awww-daemon >/dev/null || systemd-run --user --collect --quiet --unit=arch-dotfiles-awww-daemon awww-daemon --format xrgb'")

    -- One-shot per-monitor wallpaper restoration (DP-1 / eDP-1) via awww
    local restore_script = resolve_restore_script()
    hl.exec_cmd("sh -c '[ -x \"" .. restore_script .. "\" ] && \"" .. restore_script .. "\"'")

    -- Lightweight Wayland clipboard history watchers (cliphist + wl-paste in dedicated user scopes
    -- so pgrep -f never self-matches sh -c and duplicates are never launched)
    hl.exec_cmd("sh -c 'command -v cliphist >/dev/null && command -v wl-paste >/dev/null && (systemctl --user is-active --quiet arch-dotfiles-cliphist-text.service || systemd-run --user --collect --quiet --unit=arch-dotfiles-cliphist-text wl-paste --type text --watch cliphist store)'")
    hl.exec_cmd("sh -c 'command -v cliphist >/dev/null && command -v wl-paste >/dev/null && (systemctl --user is-active --quiet arch-dotfiles-cliphist-image.service || systemd-run --user --collect --quiet --unit=arch-dotfiles-cliphist-image wl-paste --type image --watch cliphist store)'")

    -- Single unified shell (Quickshell with software 2D backend from Phase 7 A/B benchmark:
    -- 81.7 MiB idle PSS, 8 threads, 0.00% idle CPU, -n prevents duplicate instances)
    hl.exec_cmd("sh -c 'pgrep -x quickshell >/dev/null || systemd-run --user --collect --quiet --unit=arch-dotfiles-quickshell --setenv=QT_QUICK_BACKEND=software --setenv=QT_LOGGING_RULES=qt.qpa.wayland.textinput=false quickshell -n'")
end)
