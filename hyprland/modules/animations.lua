-- =============================================================================
-- modules/animations.lua — Minimal, Low-Overhead Animations & Decoration
-- =============================================================================
-- Tuned for low idle/compositing cost on integrated graphics and
-- memory-constrained systems: shadows are disabled by default, while window
-- transparency and lightweight 1-pass blur sync with SettingsStore
-- (`~/.config/arch-dotfiles/settings.json`).

local function load_window_appearance()
    local defaults = {
        transparency_enabled = true,
        opacity_preset       = "subtle",
        blur_enabled         = true,
    }

    local config_home = os.getenv("XDG_CONFIG_HOME")
    if not config_home or config_home == "" then
        local home = os.getenv("HOME") or ""
        config_home = home .. "/.config"
    end

    local fh = io.open(config_home .. "/arch-dotfiles/settings.json", "r")
    if not fh then
        return defaults
    end

    local raw = fh:read("*a") or ""
    fh:close()

    local trans = raw:match('"windowTransparencyEnabled"%s*:%s*(true)')
        or raw:match('"windowTransparencyEnabled"%s*:%s*(false)')
    if trans == "true" then
        defaults.transparency_enabled = true
    elseif trans == "false" then
        defaults.transparency_enabled = false
    end

    local preset = raw:match('"windowOpacityPreset"%s*:%s*"([a-z]+)"')
    if preset == "minimal" or preset == "subtle" or preset == "glass" then
        defaults.opacity_preset = preset
    end

    local blur = raw:match('"windowBlurEnabled"%s*:%s*(true)')
        or raw:match('"windowBlurEnabled"%s*:%s*(false)')
    if blur == "true" then
        defaults.blur_enabled = true
    elseif blur == "false" then
        defaults.blur_enabled = false
    end

    return defaults
end

local appearance = load_window_appearance()

local opacity_presets = {
    minimal = { active = 0.96, inactive = 0.90 },
    subtle  = { active = 0.92, inactive = 0.86 },
    glass   = { active = 0.85, inactive = 0.78 },
}

local selected_opacity = opacity_presets[appearance.opacity_preset] or opacity_presets.subtle
local active_opacity   = appearance.transparency_enabled and selected_opacity.active or 1.0
local inactive_opacity = appearance.transparency_enabled and selected_opacity.inactive or 1.0
local blur_active      = appearance.transparency_enabled and appearance.blur_enabled

hl.config({
    decoration = {
        rounding           = 8,
        rounding_power     = 2,
        active_opacity     = active_opacity,
        inactive_opacity   = inactive_opacity,
        fullscreen_opacity = 1.0,

        shadow = {
            enabled = false,
        },

        blur = {
            enabled           = blur_active,
            size              = 4,
            passes            = 1,
            new_optimizations = true,
            ignore_opacity    = true,
        },
    },

    animations = {
        enabled = true,
    },
})

hl.curve("quick",  { type = "bezier", points = { { 0.15, 0.0 }, { 0.1, 1.0 } } })
hl.curve("linear", { type = "bezier", points = { { 0.0, 0.0 },  { 1.0, 1.0 } } })

hl.animation({ leaf = "global",     enabled = true,  speed = 3.0, bezier = "quick" })
hl.animation({ leaf = "windows",    enabled = true,  speed = 2.5, bezier = "quick" })
hl.animation({ leaf = "windowsIn",  enabled = true,  speed = 2.2, bezier = "quick",  style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true,  speed = 1.8, bezier = "linear", style = "slide" })
hl.animation({ leaf = "fade",       enabled = true,  speed = 2.0, bezier = "quick" })
hl.animation({ leaf = "layers",     enabled = true,  speed = 2.0, bezier = "quick" })
hl.animation({ leaf = "workspaces", enabled = true,  speed = 2.2, bezier = "quick",  style = "fade" })
hl.animation({ leaf = "border",     enabled = false })
