-- Touchpad gestures, written by Swipes. Change them in the Swipes app or
-- with `swipes set`; edits made here are replaced.

hl.gesture({ fingers = 3, direction = "left", action = function() hl.exec_cmd("swipes do recent-app") end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.exec_cmd("swipes do recent-app") end })
hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd("switcher show") end })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.exec_cmd("swipes do show-desktop") end })
