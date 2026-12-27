local _ = require("gettext")
local ffiutil = require("ffi/util")
local Device = require("device")
local logger = require("logger")
local PluginShare = require("pluginshare")
local UIManager = require("ui/uimanager")
local NetworkMgr = require("ui/network/manager")
local EventListener = require("ui/widget/eventlistener")
local Notification = require("ui/widget/notification")
local C_ = _.pgettext
local T = ffiutil.template

--
-- This patch automatically unlocks ScreenLockPin whenever connected to a known WiFi. You can specify a whitelist of
-- SSIDs to unlock with below.
--

-- boolean or list of accepted SSIDs
local SSID_LIST = true -- { "my-wifi", "friends-wifi" }

local function notifyUnlockedBy(ssid)
    UIManager:nextTick(function()
        Notification:notify(T(_("WiFi unlock: %1"), T(C_("WiFi unlock SSID", "%1"), ssid)), Notification.SOURCE_DISPATCHER)
    end)
end

local function checkConnection()
    assert(type(SSID_LIST) == "boolean" or type(SSID_LIST) == "table", "ACCEPT_CONNECTED must be boolean or list of SSIDs")
    if SSID_LIST == false or type(SSID_LIST) == "table" and #SSID_LIST == 0 then return nil end
    if not NetworkMgr:isConnected() then return nil end
    local nw = NetworkMgr:getCurrentNetwork()
    local ssid = nw and nw.ssid ~= "" and nw.ssid or nil
    if not ssid then return nil end
    if SSID_LIST == true then return ssid end
    assert(type(SSID_LIST) == "table")
    for _,accept_ssid in ipairs(SSID_LIST) do
        if ssid == accept_ssid then return ssid end
    end
    return nil
end

local NetworkListener = EventListener:extend {
    name = "ScreenLockPin:AutoUnlockOnWiFi",
    -- instance arguments
    on_connection = nil,
    -- UIManager flag
    invisible = true,
}

function NetworkListener:runCheck()
    local ssid = checkConnection()
    if ssid then
        self.on_connection(ssid)
        return true
    end
    return false
end

NetworkListener.onNetworkConnected = NetworkListener.runCheck

local function init()
    local nwListener = nil

    local function stopNwListener()
        if not nwListener then return end
        UIManager:close(nwListener)
        nwListener = nil
    end

    local function startNwListener()
        if nwListener ~= nil then return end
        nwListener = NetworkListener:new {
            on_connection = function(ssid)
                PluginShare.screen_lock_pin:unlock("wifi-connection")
                logger.dbg("ScreenLockPin: Auto unlock due to WiFi connection:", ssid)
                notifyUnlockedBy(ssid)
                stopNwListener()
            end,
        }
        UIManager:show(nwListener)
        if not nwListener:runCheck() and Device:hasWifiRestore() and not NetworkMgr:isConnected() then
            logger.dbg("ScreenLockPin: Prompting WiFi to restore in the background")
            NetworkMgr:restoreWifiAsync()
            NetworkMgr:scheduleConnectivityCheck()
        end
    end

    PluginShare.screen_lock_pin.plugin:register {
        id = "auto-unlock-on-wifi",
        name = "Unlock on WiFi",
        description = "Skips the device lock if any known WiFi is found.",

        onDisable = stopNwListener,
        scanShouldSkipLock = function(data)
            if data.cause ~= "resume" and data.cause ~= "boot" then return data end
            local ssid = checkConnection()
            if ssid then
                logger.dbg("ScreenLockPin: Skip lock due to WiFi connection (" .. ssid .. ")")
                data.ret = true
                notifyUnlockedBy(ssid)
            end
            return data
        end,
        onCreateLockScreen = function(data)
            -- only enable auto unlock for auto lock scenarios, not manual lock
            if data.cause == "boot" or data.cause == "resume" then startNwListener() end
        end,
        onDestroyLockScreen = stopNwListener,
    }
end

-- register init function to ScreenLockPin init hook
local onInitHookName = "on_screen_lock_pin_init"
assert(PluginShare[onInitHookName] ~= false, "ScreenLockPin already called init hook")
if PluginShare[onInitHookName] == nil then PluginShare[onInitHookName] = {} end
table.insert(PluginShare[onInitHookName], init)
