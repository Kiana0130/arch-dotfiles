-- =============================================================================
-- arch-dotfiles — Hyprland Entry Point (Target: Hyprland 0.57.0+ Lua API)
-- =============================================================================
-- This is the canonical entry point for Hyprland Lua configuration.
-- It does NOT replace ~/.config/hypr automatically; validate with:
--   Hyprland --verify-config -c hyprland/hyprland.lua
--
-- API reference verified against installed Hyprland 0.57.0:
--   /usr/share/hypr/hyprland.lua
--   /usr/share/hypr/stubs/hl.meta.lua

-- Ensure modules relative to this file can be resolved cleanly when
-- loaded directly via `Hyprland -c <path>/hyprland/hyprland.lua` or via Stow.
local source = debug.getinfo(1, "S").source
if source:sub(1, 1) == "@" then
    local config_dir = source:sub(2):match("^(.*)/[^/]+$") or "."
    package.path = config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path
end

-- Core look/behavior defaults (minimal & low-overhead baseline)
hl.config({
    general = {
        gaps_in          = 4,
        gaps_out         = 8,
        border_size      = 2,
        resize_on_border = false,
        allow_tearing    = false,
        layout           = "dwindle",

        col = {
            active_border   = "rgba(c88a4bee)",
            inactive_border = "rgba(6e5846aa)",
        },
    },

    dwindle = {
        preserve_split = true,
    },

    master = {
        new_status = "master",
    },

    misc = {
        force_default_wallpaper    = 0,
        disable_hyprland_logo      = true,
        disable_splash_rendering   = true,
        mouse_move_focuses_monitor = true,
    },

    layers = {
        allow_new_top_layers_over_existing_fullscreen = true,
        layers_hog_keyboard_focus                     = false,
    },
})

-- Load modular configuration
require("modules.environment")
require("modules.monitors")
require("modules.input")
require("modules.animations")
require("modules.window-rules")
require("modules.keybinds")
require("modules.autostart")
require("modules.theme")
