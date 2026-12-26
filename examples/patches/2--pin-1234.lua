local PluginShare = require("pluginshare")

--
-- This patch adds 1234 as valid PIN for ScreenLockPin.
--

function init()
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
end

-- register init function to ScreenLockPin init hook
local onInitHookName = "on_screen_lock_pin_init"
assert(PluginShare[onInitHookName] ~= false, "ScreenLockPin already called init hook")
if PluginShare[onInitHookName] == nil then PluginShare[onInitHookName] = {} end
table.insert(PluginShare[onInitHookName], init)
