-- ~/.config/hypr/conf/gestures.lua
-- Touchpad: swipe left/right with 4 fingers to switch workspaces (the workspaces follow your fingers)
hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })
-- 4 fingers up: all workspaces at once (theme/quickshell/Overview.qml, also SUPER + Tab)
hl.gesture({ fingers = 4, direction = "up", action = function()
  hl.exec_cmd("qs -p ~/.config/hypr/theme/quickshell/shell.qml ipc call overview toggle")
end })
