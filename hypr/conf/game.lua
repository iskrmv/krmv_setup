-- ~/.config/hypr/conf/game.lua   (required last: it has to see what the other files have set)
-- Game mode (SUPER + SHIFT + G): no animations, blur or shadows. scripts/game.sh calls krmv_game(true / false); the flag file
-- keeps it on when the config is reloaded in the middle of a game. The rest (notifications, wallpaper, power mode) is in game.sh.
local before = nil
function krmv_game(on)
  if on and not before then
    before = {
      animations = hl.get_config("animations.enabled"),
      blur = hl.get_config("decoration.blur.enabled"),
      shadow = hl.get_config("decoration.shadow.enabled"),
    }
    hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false } } })
  elseif not on and before then
    hl.config({ animations = { enabled = before.animations }, decoration = { blur = { enabled = before.blur }, shadow = { enabled = before.shadow } } })
    before = nil
  end
end

local f = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/krmv-game", "r")
if f then
  f:close()
  krmv_game(true)
end
