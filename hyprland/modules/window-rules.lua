-- =============================================================================
-- modules/window-rules.lua — Base Window & Quickshell Layer Rules
-- =============================================================================
-- Verified against Hyprland 0.57.0 `hl.window_rule` and `hl.layer_rule` APIs
-- (`/usr/share/hypr/stubs/hl.meta.lua`).

-- Ignore maximize requests from applications to keep tiling predictable.
hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

-- Fix drag/focus issues with empty XWayland helper windows.
hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

-- Quickshell Cozy Retro Planner layer surfaces (zero compositor blur/dim;
-- lightweight motion is handled directly inside QML).
hl.layer_rule({
    name    = "quickshell-top-rail",
    match   = { namespace = "^arch-dotfiles-top-rail$" },
    blur    = false,
    no_anim = true,
})

hl.layer_rule({
    name       = "quickshell-dynamic-island",
    match      = { namespace = "^arch-dotfiles-island$" },
    blur       = false,
    dim_around = false,
    no_anim    = true,
})

hl.layer_rule({
    name    = "quickshell-dashboard-widgets",
    match   = { namespace = "^arch-dotfiles-widget-.*$" },
    blur    = false,
    no_anim = true,
})

hl.layer_rule({
    name    = "quickshell-osd",
    match   = { namespace = "^arch-dotfiles-osd$" },
    blur    = false,
    no_anim = true,
})
