-- ~/.config/hypr/conf/rules.lua
-- Ignore "maximize" requests from apps (this rule is part of Hyprland's own default config).
-- Without it, apps such as Tor Browser, Firefox or kitty can maximize themselves and cover the whole screen.
hl.window_rule({
  name = "suppress-maximize-events",
  match = { class = ".*" },
  suppress_event = "maximize",
})

-- The calculator is a small app: open it floating in the middle of the screen instead of tiling it
hl.window_rule({
  name = "calculator-floating",
  match = { class = "^arithmetic$" },
  float = true,
  center = true,
})

-- Omen Control and the screenshot editor are tools you open for a moment
hl.window_rule({
  name = "tools-floating",
  match = { class = "^(omen-control|org\\.satty\\.satty|com\\.gabm\\.satty)$" },
  float = true,
  center = true,
})

-- The drop-down terminal (scripts/dropterm.sh): the full width of the screen, right under the bar, on its own special workspace
hl.window_rule({
  name = "drop-down-terminal",
  match = { class = "^krmv-drop$" },
  workspace = "special:term",
  float = true,
  size = { "monitor_w", "monitor_h * 0.45" },
  move = { 0, 32 },
})

-- Waydroid (and some games/VMs) ask Hyprland to forward ALL shortcuts to them, which silently disables
-- SUPER + K, SUPER + Q and friends while they are focused. Never allow that.
hl.window_rule({
  name = "no-shortcut-inhibit",
  match = { class = ".*" },
  no_shortcuts_inhibit = true,
})

-- The screenshot selection overlay must disappear at once, otherwise its fade-out ends up in the picture.
hl.layer_rule({
  name = "no-selection-fade",
  match = { namespace = "^selection$" },
  no_anim = true,
})

-- the frozen screen of the screenshot tool must appear and vanish instantly, without any transition
hl.layer_rule({
  name = "no-picker-fade",
  match = { namespace = "^hyprpicker$" },
  no_anim = true,
})

-- The shell's own windows (panels, Settings, notifications, power menu, volume box ...) open and close with one effect that they draw
-- themselves (theme/quickshell/Reveal.qml). Without this rule Hyprland played a second one on top and kept a picture of the closed
-- panel on the screen while the next one was already opening.
hl.layer_rule({
  name = "krmv-ui-own-animation",
  match = { namespace = "^krmv-(ui|frame)$" },          -- frame: the red frame around the area that is being recorded
  no_anim = true,
})

-- Blur behind the Quickshell windows (the bar, panels, popups, Settings, notifications). It is a layer rule, switched on and off in
-- SUPER + I > Appearance > Glass (the handle is global so `hyprctl eval` can reach it). It only shows when the windows are see-through.
-- ignore_alpha: pixels that are almost fully transparent (the empty space around a panel) are not blurred.
local blur_state = "on"
local af = io.open((os.getenv("HOME") or "") .. "/.local/state/krmv-setup/appearance.conf", "r")
if af then
  for line in af:lines() do
    local k, v = line:match("^([%w_]+)=(.*)$")
    if k == "blur" and v == "off" then blur_state = "off" end
  end
  af:close()
end
krmv_blur = hl.layer_rule({
  name = "krmv-quickshell-blur",
  match = { namespace = "^(quickshell|krmv-ui)$" },
  blur = true,
  blur_popups = true,
  ignore_alpha = 0.2,
})
if blur_state == "off" then krmv_blur:set_enabled(false) end
