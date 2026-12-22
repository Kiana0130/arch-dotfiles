-- =============================================================================
-- modules/input.lua — Keyboard, Pointer, Focus-Follows-Mouse & Touchpad
-- =============================================================================
-- Focus options verified against Hyprland 0.57.0 (`/usr/share/hypr/stubs/hl.meta.lua`).
-- Companion multi-monitor & layer focus options live in `hyprland.lua`:
--   misc.mouse_move_focuses_monitor = true
--   layers.layers_hog_keyboard_focus = false

hl.config({
    input = {
        kb_layout                   = "us",
        kb_variant                  = "",
        kb_model                    = "",
        kb_options                  = "",
        kb_rules                    = "",

        -- Strict focus-follows-mouse across tiled, floating, and multi-monitor windows
        follow_mouse                = 1,
        follow_mouse_threshold      = 0,
        mouse_refocus               = true,
        float_switch_override_focus = 2,
        focus_on_close              = 0,
        swallow_focus_click         = false,

        sensitivity                 = 0,
        repeat_rate                 = 35,
        repeat_delay                = 250,

        touchpad = {
            natural_scroll = false,
            tap_to_click   = true,
        },
    },
})

-- Three-finger horizontal swipe switches workspaces (Hyprland 0.57.0 API)
hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})
