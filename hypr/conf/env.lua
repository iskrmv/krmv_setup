-- ~/.config/hypr/conf/env.lua
-- Neovim is the default editor (yazi, git, sudoedit ... use these)
hl.env("EDITOR", "nvim")
hl.env("VISUAL", "nvim")

-- The cursor theme and size come from SUPER + I > Appearance (saved in ~/.local/state/krmv-setup/appearance.conf)
local home = os.getenv("HOME") or ""
local cursor_theme, cursor_size = nil, "24"
local af = io.open(home .. "/.local/state/krmv-setup/appearance.conf", "r")
if af then
  for line in af:lines() do
    local k, v = line:match("^([%w_]+)=(.*)$")
    if k == "cursor" and v ~= "" and v ~= "default" then cursor_theme = v
    elseif k == "cursor_size" and tonumber(v) then cursor_size = v end
  end
  af:close()
end
hl.env("XCURSOR_SIZE", cursor_size)
hl.env("HYPRCURSOR_SIZE", cursor_size)
if cursor_theme then
  hl.env("XCURSOR_THEME", cursor_theme)
  hl.env("HYPRCURSOR_THEME", cursor_theme)
end
-- FPS and temperatures in games while game mode is on (SUPER + I > System > Game mode; scripts/game.sh writes the file)
local hud = home .. "/.local/state/krmv-setup/"
local hf = io.open(hud .. "mangohud.conf", "r")
local hoff = io.open(hud .. "hud-off", "r")
if hf and not hoff then
  hl.env("MANGOHUD", "1")
  hl.env("MANGOHUD_CONFIGFILE", hud .. "mangohud.conf")
end
if hf then hf:close() end
if hoff then hoff:close() end
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct:qt5ct")   -- Qt apps (Qt6 and Qt5) follow the dark palette from qt6ct / qt5ct
hl.env("QT_STYLE_OVERRIDE", "Fusion")
-- Native Wayland for Electron/Chromium/Firefox apps: same scroll speed and smoothness as the rest of the desktop
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("MOZ_ENABLE_WAYLAND", "1")
