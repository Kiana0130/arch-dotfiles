-- =============================================================================
-- modules/animations.lua — Minimal, Low-Overhead Animations & Decoration
-- =============================================================================
-- Tuned for low idle/compositing cost on integrated graphics and
-- memory-constrained systems: blur and shadows are disabled by default.

hl.config({
    decoration = {
        rounding         = 8,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled = false,
        },

        blur = {
            enabled = false,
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
