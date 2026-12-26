local PluginShare = require("pluginshare")
local UIManager = require("ui/uimanager")

-- wait for ScreenLockPin to initialize
UIManager:nextTick(function()
    local slp = PluginShare.screen_lock_pin

    local myPlugin = {
        id = "pin-1234",
        name = "Unlock with 1234",
        onPinValidate = function(data)
            require("logger").dbg("Checking 1234 PIN with", require("dump")(data))
            if data.input == "1234" then slp:unlock("plugin:pin-1234") end
        end,
    }

    slp.plugin:register(myPlugin)
    assert(slp.plugin:isActive(myPlugin), "Failed to activate plugin " .. myPlugin.id)
end)
