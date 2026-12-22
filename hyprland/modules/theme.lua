-- =============================================================================
-- modules/theme.lua — Optional Matugen Dynamic Palette Loader (Cozy Retro Theme)
-- =============================================================================
-- Safely loads generated border colors from XDG cache (outside Git) produced
-- by Matugen 4.2.0 + scripts/set-wallpaper.sh.
-- Falls back silently to the Cozy Retro defaults in hyprland.lua if missing/invalid.

local home = os.getenv("HOME") or ""
local cache_home = os.getenv("XDG_CACHE_HOME")
if not cache_home or cache_home == "" then
    cache_home = home .. "/.cache"
end

local theme_file = cache_home .. "/arch-dotfiles/theme/hyprland-colors.lua"
local fh = io.open(theme_file, "r")
if fh then
    fh:close()
    local ok, palette = pcall(dofile, theme_file)
    if ok and type(palette) == "table" then
        local col = {}
        if type(palette.active_border) == "string" and palette.active_border ~= "" then
            col.active_border = palette.active_border
        end
        if type(palette.inactive_border) == "string" and palette.inactive_border ~= "" then
            col.inactive_border = palette.inactive_border
        end
        if next(col) ~= nil then
            hl.config({
                general = {
                    col = col,
                },
            })
        end
    end
end
