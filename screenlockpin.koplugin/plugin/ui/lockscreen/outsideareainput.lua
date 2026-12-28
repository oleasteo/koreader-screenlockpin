local _ = require("gettext")
local util = require("util")
local logger = require("logger")
local Device = require("device")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Screen = Device.screen

local mathu = require("plugin/util/math")
local pluginSettings = require("plugin/settings")

-- all gestures that include these actions will be cloned from the reader or filemanager configured gestures (whichever
-- is running behind the lock screen)
local GESTURE_ACTIONS_CLONE = {
    screenlockpin_unlock = true,
    suspend = true,
    show_frontlight_dialog = true,
    toggle_frontlight = true,
    set_frontlight = true,
    increase_frontlight = true,
    decrease_frontlight = true,
    set_frontlight_warmth = true,
    increase_frontlight_warmth = true,
    decrease_frontlight_warmth = true,
}

local function hasActionToClone(actions)
    for name in pairs(GESTURE_ACTIONS_CLONE) do if actions[name] then return true end end
    return false
end

local OutsideAreaInput = InputContainer:extend {
    name = "SLPOutsideArea",
    content_region = nil,
    cloned_gestures_count = 0,
    ui = nil,
}

function OutsideAreaInput:init()
    self.ui = require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
    self:setupGestureEvents()
    local mode = pluginSettings.getFrontlightMode()
    if mode ~= "off" and Device:isTouchDevice() then
        -- use a function to adapt to screen resize
        local range = function () return Screen:getSize() end
        if mode ~= "long-press" then
            self.ges_events.TapScreen = { GestureRange:new{ ges = "tap", range = range } }
        end
        self.ges_events.HoldScreen = { GestureRange:new{ ges = "hold", range = range } }
    end
    self.screen_mid = Screen:getHeight() / 2
    if Device:hasFrontlight() then
        self.brightness_step = math.floor(Device.powerd.fl_max / 5 + 0.5)
    end
end

function OutsideAreaInput:_cloneGestureEvent(ui, key)
    if util.stringStartsWith(key, "multiswipe") then
        -- multiswipe gestures all map to the same gesture event; must only be copied once
        key = "multiswipe"
    end
    if self.ges_events[key] then return false end
    local ui_gesture = ui._zones[key]
    local ui_handler = ui_gesture.handler
    if not ui_gesture or not ui_handler then return false end
    logger.dbg("ScreenLockPin: Cloning gesture for lock screen", key)
    local clone_event_name = "Gesture" .. (self.cloned_gestures_count) .. "_" .. key
    self.ges_events[key] = {
        event = clone_event_name,
        ui_gesture.gs_range,
    }
    self["on"..clone_event_name] = function(_, _, ges)
        if ui_gesture.gs_range.ges == "tap" or ui_gesture.gs_range.ges == "hold" then
            -- don't call handler for tap / hold within content region
            if not mathu.isOutside(ges.pos, self.content_region) then return false end
        end
        return ui_handler(ges)
    end
    self.cloned_gestures_count = self.cloned_gestures_count + 1
    return true
end

function OutsideAreaInput:setupGestureEvents()
    if not Device:isTouchDevice() then return end
    local ui_actions = self.ui and self.ui.gestures and self.ui.gestures.gestures
    if not ui_actions then return end
    for key, actions in pairs(ui_actions) do
        if hasActionToClone(actions) then self:_cloneGestureEvent(self.ui, key) end
    end
end

function OutsideAreaInput:nextBrightness(direction)
    if not self.brightness_step then return end
    local brightness = Device.powerd:frontlightIntensity()
    local step = direction >= 0 and self.brightness_step or -self.brightness_step
    Device.powerd:setIntensity(mathu.clamp(brightness + step, Device.powerd.fl_min, Device.powerd.fl_max))
end

function OutsideAreaInput:maxBrightness(direction)
    Device.powerd:setIntensity(direction >= 0 and Device.powerd.fl_max or Device.powerd.fl_min)
end

function OutsideAreaInput:onTapScreen(_, ges)
    if not ges or not ges.pos or not self.content_region then return false end
    if not mathu.isOutside(ges.pos, self.content_region) then return false end
    self:nextBrightness(self.screen_mid - ges.pos.y)
    -- consume event
    return true
end

function OutsideAreaInput:onHoldScreen(_, ges)
    if not ges or not ges.pos or not self.content_region then return false end
    if not mathu.isOutside(ges.pos, self.content_region) then return false end
    if pluginSettings.getFrontlightMode() == "long-press" then
        self:nextBrightness(self.screen_mid - ges.pos.y)
    else
        self:maxBrightness(self.screen_mid - ges.pos.y)
    end
    -- consume event
    return true
end

function OutsideAreaInput:relayout(dimen)
    self.screen_mid = dimen.h / 2
    self.ui:updateTouchZonesOnScreenResize(dimen)
end

return OutsideAreaInput
