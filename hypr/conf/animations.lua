-- ~/.config/hypr/conf/animations.lua
-- Transitions: windows opening / closing / moving, workspaces, fades, layers (rofi, bar popups), borders.
-- Everything is chosen in  SUPER + I > Appearance > Animations  and saved in ~/.local/state/krmv-setup/animations.conf :
--   preset    = off | snappy | sharp | classic | calm | smooth | fluid | spring | playful      (sharp = short and crisp, the default)
--   speed     = slow | normal | fast
--   window    = auto | pop | zoom | slide | rise | drop | gnome | fade          (how a window appears; auto = what the preset uses)
--   workspace = auto | slide | vertical | fade | slidefade | vertfade           (how workspaces change)
--   popup     = grow | zoom | slide | fade | none                               (the shell's panels and popups: theme/quickshell/Reveal.qml)
-- "classic" leaves Hyprland's own animations untouched (the look you had before this file existed).
-- Every call is wrapped in pcall: a leaf that your Hyprland version does not know is simply skipped.
local home = os.getenv("HOME") or ""
local cfg = { preset = "sharp", speed = "normal", window = "auto", workspace = "auto" }

local f = io.open(home .. "/.local/state/krmv-setup/animations.conf", "r")
if f then
  for line in f:lines() do
    local k, v = line:match("^(%w+)=(%w+)$")
    if k and cfg[k] ~= nil then cfg[k] = v end
  end
  f:close()
else
  local old = io.open(home .. "/.local/state/krmv-setup/animations", "r")      -- the single-word file of an older version
  if old then
    local v = old:read("*l")
    old:close()
    if v and v:match("^%w+$") then cfg.preset = v end
  end
end

if cfg.preset == "off" then
  pcall(hl.config, { animations = { enabled = false } })
  return
end
pcall(hl.config, { animations = { enabled = true } })
-- A window that you drag or resize with the mouse follows the pointer directly. (Animated, it lagged behind and felt heavy.)
pcall(hl.config, { misc = { animate_manual_resizes = false, animate_mouse_windowdragging = false } })

local function curve(name, p1, p2)
  pcall(hl.curve, name, { type = "bezier", points = { p1, p2 } })
end
-- Hyprland wants the curve in the field "bezier" (or "spring")
local pace = ({ slow = 1.6, fast = 0.65 })[cfg.speed] or 1
local springs = { krmv_spring = true, krmv_settle = true }
local function anim(leaf, speed, c, style)
  local a = { leaf = leaf, enabled = true, speed = speed * pace, style = style }
  if springs[c] then a.spring = c else a.bezier = c end
  pcall(hl.animation, a)
end

-- curves
curve("krmv_sharp", { 0.22, 1.0 },  { 0.36, 1.0 })     -- crisp: fast start, short soft landing (ease-out quint)
curve("krmv_out",   { 0.16, 1.0 },  { 0.30, 1.0 })     -- a little longer landing
curve("krmv_boing", { 0.30, 1.35 }, { 0.50, 1.0 })     -- a bounce (only for windows that appear)
curve("krmv_fluid", { 0.05, 0.7 },  { 0.10, 1.0 })     -- leaves at once, then glides for a long time
-- springs: the first one swings a little past its goal (windows that appear), the second one comes to rest without swinging
pcall(hl.curve, "krmv_spring", { type = "spring", mass = 1, stiffness = 170, dampening = 18, damping = 18 })
pcall(hl.curve, "krmv_settle", { type = "spring", mass = 1, stiffness = 170, dampening = 26, damping = 26 })

-- the styles you can pick in Settings
local windowStyles = { pop = "popin 85%", zoom = "popin 55%", slide = "slide", rise = "slide bottom", drop = "slide top", gnome = "gnomed", fade = "popin 100%" }
local workspaceStyles = { slide = "slide", vertical = "slidevert", fade = "fade", slidefade = "slidefade 25%", vertfade = "slidefadevert 25%" }

-- Two rules keep things from lying on top of each other:
--   1. What closes leaves FAST and right away (short, the same ease-out curve). It used to start slowly: after 200 of the 250 ms
--      a closing window or panel was still 75 % visible, while the next one was already open in the same place.
--   2. The old and the new workspace move with the SAME curve and the SAME speed, so they stay edge to edge. With different curves
--      the new one slid over the old one by almost the whole screen.
-- A bounce (playful) is used only for windows that appear. A bouncing move or workspace would run into its neighbours.
-- the presets: speed (higher = slower) per group, curve, and the default styles
local presets = {
  snappy  = { c = "krmv_sharp", move = "krmv_sharp", win = "popin 96%",  ws = "slidefade 12%", layers = "fade",
              s = { wIn = 1.6, wOut = 1.0, wMove = 1.8, fIn = 1.4, fOut = 0.9, fSwitch = 1.4, fDim = 2, fLayers = 1.2, layers = 1.2, border = 2, ws = 1.9 } },
  sharp   = { c = "krmv_sharp", move = "krmv_sharp", win = "popin 93%",  ws = "slide",         layers = "fade",
              s = { wIn = 2.6, wOut = 1.6, wMove = 2.8, fIn = 2, fOut = 1.2, fSwitch = 2, fDim = 3, fLayers = 1.6, layers = 1.8, border = 4,  ws = 3 } },
  calm    = { c = "krmv_out",   move = "krmv_out", win = "popin 95%",  ws = "fade",          layers = "fade",
              s = { wIn = 3.5, wOut = 2,   wMove = 3.5, fIn = 3, fOut = 1.6, fSwitch = 3, fDim = 4, fLayers = 2.2, layers = 2.2, border = 5, ws = 4 } },
  smooth  = { c = "krmv_out",   move = "krmv_out", win = "popin 82%",  ws = "slidefade 24%", layers = "fade",
              s = { wIn = 5,   wOut = 2.6, wMove = 5, fIn = 4,   fOut = 2,   fSwitch = 4, fDim = 5, fLayers = 2.6, layers = 2.8,  border = 8,  ws = 6 } },
  fluid   = { c = "krmv_fluid", move = "krmv_fluid", win = "popin 88%",  ws = "slide",         layers = "fade",
              s = { wIn = 4.5, wOut = 2.4, wMove = 4.5, fIn = 3, fOut = 1.8, fSwitch = 3, fDim = 5, fLayers = 2.4, layers = 2.6, border = 6, ws = 5 } },
  spring  = { c = "krmv_spring", move = "krmv_settle", fade = "krmv_out", win = "popin 80%", ws = "slide", layers = "fade",
              s = { wIn = 5,   wOut = 2.4, wMove = 5, fIn = 3,   fOut = 1.8, fSwitch = 3, fDim = 5, fLayers = 2.4, layers = 2.6, border = 6, ws = 5 } },
  playful = { c = "krmv_boing", move = "krmv_out",   win = "popin 65%",  ws = "slide",         layers = "popin 85%",
              s = { wIn = 5,   wOut = 2.6, wMove = 5, fIn = 3,   fOut = 2,   fSwitch = 4, fDim = 5, fLayers = 2.6, layers = 3,   border = 8,  ws = 5 } },
}

local p = presets[cfg.preset]
if cfg.preset == "classic" then
  -- Hyprland's defaults stay as they are. Only a style you picked yourself is applied on top.
  -- (or the speed)
  p = { c = "krmv_out", move = "krmv_out", win = "popin 87%", ws = "slide", layers = "fade",
        s = { wIn = 4.1, wOut = 1.5, wMove = 4.8, ws = 2 } }
  if cfg.window == "auto" and cfg.workspace == "auto" and cfg.speed == "normal" then return end
end
if not p then return end

local win = windowStyles[cfg.window] or p.win
local ws = workspaceStyles[cfg.workspace] or p.ws
local s = p.s
local calm_c = p.fade or p.move            -- for fades, closing and borders: never a bounce, a fade cannot be more than fully visible

anim("global", s.wMove or 4, p.move)
-- windows
anim("windowsIn",   s.wIn,   p.c,   win)
anim("windowsOut",  s.wOut,  calm_c, win)
anim("windowsMove", s.wMove, p.move)
-- fades
if s.fIn then
  local m = calm_c
  anim("fadeIn", s.fIn, m);           anim("fadeOut", s.fOut, m)
  anim("fadeSwitch", s.fSwitch, m);   anim("fadeDim", s.fDim, m)
  anim("fadeShadow", s.fDim, m);      anim("fadeLayers", s.fLayers, m)
  anim("fadeLayersIn", s.fLayers, m); anim("fadeLayersOut", s.fLayers, m)
  -- popups: menus of apps, and the bar's popups. The bar draws its own opening effect, so this one is only a breath.
  anim("fadePopups", 0.8, m); anim("fadePopupsIn", 0.8, m); anim("fadePopupsOut", 0.8, m)
end
-- layers: rofi and other programs (the panels, Settings and notifications animate themselves: conf/rules.lua, "krmv-ui")
if s.layers then
  anim("layers",    s.layers, calm_c,   p.layers)
  anim("layersIn",  s.layers, p.fade or p.c,   p.layers)
  anim("layersOut", s.layers, calm_c, p.layers)
end
-- borders
if s.border then anim("border", s.border, calm_c) end
-- the screen magnifier (SUPER + wheel) glides from step to step
anim("zoomFactor", 2.2, "krmv_out")
-- workspaces (and the special workspace: the drop-down terminal comes down from the top and goes back up)
for _, leaf in ipairs({ "workspaces", "workspacesIn", "workspacesOut" }) do anim(leaf, s.ws, p.move, ws) end
anim("specialWorkspace", s.ws, p.move, "slidefadevert top 45%")
anim("specialWorkspaceIn", s.ws, p.move, "slidefadevert top 45%")
anim("specialWorkspaceOut", s.ws, p.move, "slidefadevert bottom 45%")          -- "bottom" on the way out = upwards
