-- =============================================================================
-- modules/keybinds.lua — Core & Restored Personal Keybindings
-- =============================================================================
-- Verified against Hyprland 0.57.0 `hl.bind`, `hl.gesture`, and `hl.dsp.*` API.
-- Preserves familiar muscle-memory bindings migrated from legacy config to
-- native Hyprland 0.57 + Quickshell `arch-dotfiles` IPC.

local mainMod  = "SUPER"
local terminal = "foot"

-- --- Core Applications ---
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + B",      hl.dsp.exec_cmd("brave"))
hl.bind(mainMod .. " + E",      hl.dsp.exec_cmd("dolphin"))
hl.bind(mainMod .. " + L",      hl.dsp.exec_cmd("hyprlock"), { locked = true })
hl.bind("XF86PowerOff",         hl.dsp.exec_cmd("hyprlock"), { locked = true })

-- --- Window Management ---
hl.bind(mainMod .. " + Q",         hl.dsp.window.close())
hl.bind(mainMod .. " + F",         hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + O",         hl.dsp.window.set_prop({ prop = "opaque", value = "toggle" }))
hl.bind(mainMod .. " + P",         hl.dsp.window.pseudo())
hl.bind(mainMod .. " + J",         hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + R",         hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exit())

-- --- Focus Movement ---
hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + Up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + Down",  hl.dsp.focus({ direction = "down" }))

-- --- Move Window Direction ---
hl.bind(mainMod .. " + CTRL + Left",  hl.dsp.window.move({ direction = "l" }))
hl.bind(mainMod .. " + CTRL + Right", hl.dsp.window.move({ direction = "r" }))
hl.bind(mainMod .. " + CTRL + Up",    hl.dsp.window.move({ direction = "u" }))
hl.bind(mainMod .. " + CTRL + Down",  hl.dsp.window.move({ direction = "d" }))

-- --- Resize Active Window ---
hl.bind(mainMod .. " + SHIFT + Left",  hl.dsp.window.resize({ x = -50, y = 0,   relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + Right", hl.dsp.window.resize({ x = 50,  y = 0,   relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + Up",    hl.dsp.window.resize({ x = 0,   y = -50, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + Down",  hl.dsp.window.resize({ x = 0,   y = 50,  relative = true }), { repeating = true })

-- --- Quickshell (`arch-dotfiles`) Dynamic Island & Dashboard IPC ---
hl.bind(mainMod .. " + Space",     hl.dsp.exec_cmd("quickshell ipc call island openTab search"))
hl.bind(mainMod .. " + C",         hl.dsp.exec_cmd("quickshell ipc call island toggleClipboard"))
hl.bind(mainMod .. " + X",         hl.dsp.exec_cmd("quickshell ipc call island togglePower"))
hl.bind(mainMod .. " + A",         hl.dsp.exec_cmd("quickshell ipc call island toggle"))
hl.bind(mainMod .. " + M",         hl.dsp.exec_cmd("quickshell ipc call island openTab music"))
hl.bind(mainMod .. " + W",         hl.dsp.exec_cmd("quickshell ipc call island openTab wallpapers"))
hl.bind(mainMod .. " + N",         hl.dsp.exec_cmd("quickshell ipc call island openTab notifications"))
hl.bind(mainMod .. " + V",         hl.dsp.exec_cmd("quickshell ipc call island openTab controls"))
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("quickshell ipc call island openTab tasks"))
hl.bind(mainMod .. " + D",         hl.dsp.exec_cmd("quickshell ipc call dashboard toggle"))
hl.bind(mainMod .. " + S",         hl.dsp.exec_cmd("quickshell ipc call dashboard toggle"))
hl.bind(mainMod .. " + SHIFT + D", hl.dsp.exec_cmd("quickshell ipc call dashboard toggleEdit"))

-- --- Screenshots (`grim` + `slurp` + `wl-copy`) ---
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("grim -g \"$(slurp)\" - | wl-copy"), { locked = true })
hl.bind("Print",                   hl.dsp.exec_cmd("sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && f=\"$HOME/Pictures/Screenshots/$(date +%Y%m%d-%H%M%S).png\" && grim -g \"$(slurp)\" \"$f\" && wl-copy < \"$f\"'"), { locked = true })
hl.bind("SUPER + Print",           hl.dsp.exec_cmd("sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && f=\"$HOME/Pictures/Screenshots/$(date +%Y%m%d-%H%M%S).png\" && grim \"$f\" && wl-copy < \"$f\"'"), { locked = true })

-- --- Workspaces 1..10 (10 maps to key 0) ---
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- --- Special Workspace (Scratchpad) ---
hl.bind(mainMod .. " + grave",         hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + grave", hl.dsp.window.move({ workspace = "special:magic" }))

-- --- Mouse Workspace Cycling & Window Drag/Resize ---
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + mouse:272",  hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273",  hl.dsp.window.resize(), { mouse = true })

-- --- Hardware Keys (Audio, Brightness, Media) ---
hl.bind("XF86AudioRaiseVolume",     hl.dsp.exec_cmd("sh -c 'wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ && quickshell ipc call osd volume'"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",     hl.dsp.exec_cmd("sh -c 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && quickshell ipc call osd volume'"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",            hl.dsp.exec_cmd("sh -c 'wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && quickshell ipc call osd volume'"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",         hl.dsp.exec_cmd("sh -c 'wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle && quickshell ipc call osd mic'"),      { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",      hl.dsp.exec_cmd("sh -c 'p=$(brightnessctl -e4 -n2 -m set 5%+ | cut -d, -f4 | tr -d \"%\") && quickshell ipc call osd brightnessVal \"$p\"'"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",    hl.dsp.exec_cmd("sh -c 'p=$(brightnessctl -e4 -n2 -m set 5%- | cut -d, -f4 | tr -d \"%\") && quickshell ipc call osd brightnessVal \"$p\"'"), { locked = true, repeating = true })
hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.exec_cmd("playerctl play-pause"),                        { locked = true })
hl.bind("XF86AudioNext",            hl.dsp.exec_cmd("playerctl next"),                                 { locked = true })
hl.bind("XF86AudioPause",           hl.dsp.exec_cmd("playerctl play-pause"),                           { locked = true })
hl.bind("XF86AudioPlay",            hl.dsp.exec_cmd("playerctl play-pause"),                           { locked = true })
hl.bind("XF86AudioPrev",            hl.dsp.exec_cmd("playerctl previous"),                             { locked = true })
