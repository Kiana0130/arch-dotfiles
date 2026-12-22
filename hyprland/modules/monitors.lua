-- =============================================================================
-- modules/monitors.lua — Portable Monitor Configuration
-- =============================================================================
-- Uses a wildcard output rule so no specific connector names (e.g. specific
-- display outputs) are hardcoded in the public repository.
-- Per-machine overrides can be placed outside Git (or in an untracked *.local.lua).

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})
