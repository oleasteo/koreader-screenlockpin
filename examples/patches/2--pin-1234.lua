local function init(slp)
    local myPlugin = {
        id = "pin-1234",
        name = "Unlock with 1234",
        description = "Adds a master PIN to unlock the device. Mainly for testing and as a simple example plugin patch.",

        onPinValidate = function(data)
            if data.input == "1234" then slp:unlock("plugin:pin-1234") end
        end,
    }

    slp.plugin:register(myPlugin)
end

-- call init function on SLP init

local function onScreenLockPinReady(cb)
    local PluginShare = require("pluginshare")
    if PluginShare.screen_lock_pin then
        -- already ready
        cb(PluginShare.screen_lock_pin)
    else
        -- register init function to ScreenLockPin init hook
        local onInitHookName = "on_screen_lock_pin_init"
        assert(PluginShare[onInitHookName] ~= false, "ScreenLockPin already called init hook")
        if PluginShare[onInitHookName] == nil then PluginShare[onInitHookName] = {} end
        table.insert(PluginShare[onInitHookName], cb)
    end
end
onScreenLockPinReady(init)
