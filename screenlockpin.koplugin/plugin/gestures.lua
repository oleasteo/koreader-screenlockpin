local _ = require("gettext")
local Device = require("device")
local PluginShare = require("pluginshare")

local Gestures = PluginShare.Gestures
local compatible = Gestures ~= nil
if not compatible or not Device:isTouchDevice() then
  return { instance = nil, compatible = compatible }
end

local ScreenLockPinGestures = Gestures:extend {
  -- static
  instance = nil,
  compatible = compatible,

  -- input
  ui = nil, -- optional if app is not root UI
  app = nil,

  -- state
  menu_items = {},
}

function ScreenLockPinGestures:init()
  Gestures.init(self)
  self:addToMainMenu(self.menu_items)
end

-- override with noop; intervals are global, not app specific
function ScreenLockPinGestures:addIntervals() end

ScreenLockPinGestures.instance = ScreenLockPinGestures:new {
  app = Gestures.defineApp({
    key = "gesture_screenlockpin",
    menu_title = _("Gestures on lock screen"),
    hide_section = {
      double_tap = true,
    },
  }),
}

return ScreenLockPinGestures
