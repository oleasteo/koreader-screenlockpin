local _ = require("gettext")
local logger = require("logger")
local Dispatcher = require("dispatcher")
local PluginShare = require("pluginshare")
local Notification = require("ui/widget/notification")
local EventListener = require("ui/widget/eventlistener")

local ScreenLockPinPublicApi = require("plugin/publicapi")
local pluginMenu = require("plugin/menu")
local pluginSettings = require("plugin/settings")
local pluginRegistry = require("plugin/pluginregistry")
local PluginUpdateMgr = require("plugin/updatemanager")
local PluginKeyListener = require("plugin/keylistener")
local onBootHook = require("plugin/util/onboothook")
local screensaverUtil = require("plugin/util/screensaverutil")
local lockscreenCtrl = require("plugin/ui/ctrl/lockscreenctrl")
local initialSetupCtrl = require("plugin/ui/ctrl/initialsetup")

local ScreenLockPinPlugin = EventListener:extend {
    public_api = ScreenLockPinPublicApi
}

-- booting | up | down
local globals_state = "booting"
local last_suspend_ts = 0

local function onBoot()
    if not pluginSettings.shouldLockOnBoot() then
        if PluginUpdateMgr.instance then PluginUpdateMgr.instance:ping() end
        return
    end
    -- make sure to use up disable next with higher priority than other disables
    local tmp_disabled = pluginSettings.useDisableNext()
    if not tmp_disabled and not pluginSettings.getEnabled() then
        if PluginUpdateMgr.instance then PluginUpdateMgr.instance:ping() end
        return
    end
    if tmp_disabled then
        -- no update manager ping as those temporary disables suggest the user doesn't want any
        -- disruptions
        return
    end
    logger.dbg("ScreenLockPin: lock on boot")
    screensaverUtil.showWhileAwake("lockonboot")
    lockscreenCtrl.showOrClearLockScreen("boot")
end

local function initPublicApi()
    if PluginShare.screen_lock_pin ~= nil then return end
    PluginShare.screen_lock_pin = ScreenLockPinPublicApi
    if type(PluginShare.on_screen_lock_pin_init) == "table" then
        for i,fn in ipairs(PluginShare.on_screen_lock_pin_init) do
            assert(type(fn) == "function", "Expected on_screen_lock_pin_init[" .. i .. "] to be a function")
            fn(ScreenLockPinPublicApi)
        end
        PluginShare.on_screen_lock_pin_init = false
    end
end

local function initDispatcherActions()
    Dispatcher:registerAction("screenlockpin_enable", {
        category  = "none",
        event     = "EnableLockScreen",
        title     = _("Enable lock screen"),
        device    = true,
    })
    Dispatcher:registerAction("screenlockpin_disable", {
        category  = "none",
        event     = "DisableLockScreen",
        title     = _("Disable lock screen"),
        device    = true,
    })
    Dispatcher:registerAction("screenlockpin_disable_next", {
        category  = "none",
        event     = "DisableNextLockScreen",
        title     = _("Disable lock screen once"),
        device    = true,
    })
    Dispatcher:registerAction("screenlockpin_toggle", {
        category  = "none",
        event     = "ToggleLockScreenEnabled",
        title     = _("En/disable lock screen"),
        device    = true,
    })
    Dispatcher:registerAction("screenlockpin_lock", {
        category  = "none",
        event     = "LockScreen",
        title     = _("Lock the device"),
        device    = true,
    })
    Dispatcher:registerAction("screenlockpin_unlock", {
        category  = "none",
        event     = "UnlockScreen",
        title     = _("Unlock the device"),
        device    = true,
        separator = true,
    })
end

local function freeDispatcherActions()
    Dispatcher:removeAction("screenlockpin_enable")
    Dispatcher:removeAction("screenlockpin_disable")
    Dispatcher:removeAction("screenlockpin_disable_next")
    Dispatcher:removeAction("screenlockpin_toggle")
    Dispatcher:removeAction("screenlockpin_lock")
    Dispatcher:removeAction("screenlockpin_unlock")
end

local function initGlobals()
    if globals_state == "up" then return end

    logger.dbg("ScreenLockPin: plugin init (globals)")

    pluginSettings.init()
    initDispatcherActions()
    initPublicApi()

    PluginShare.plugin_updater_v1.registerPause(function ()
        if lockscreenCtrl.isActive() then return "ScreenLockPin:LockScreen" end
        return false
    end)

    PluginUpdateMgr.instance = PluginUpdateMgr:new {
        between_checks = pluginSettings.getCheckUpdateInterval(),
        between_remind = pluginSettings.getUpdateReminderInterval(),
    }

    PluginKeyListener.rewireHotkeys()

    if globals_state == "booting" then
        logger.dbg("ScreenLockPin: monkey-patching UIManager:run")
        onBootHook.enable(onBoot)
    else
        -- a plugin gets onEnable during registry:add, so we only have to call it again if the plugin was actively
        -- stopped and re-started
        pluginRegistry:callHook("onEnable", { cause = "plugin-restart" })
    end

    initialSetupCtrl.checkAndRun()

    globals_state = "up"
end

local function freeGlobals()
    if globals_state ~= "up" then return end
    logger.dbg("ScreenLockPin: plugin teardown (globals)")
    onBootHook.disable()
    pluginSettings.destruct()
    freeDispatcherActions()
    PluginShare.screen_lock_pin = nil
    PluginShare.on_screen_lock_pin_init = nil
    PluginUpdateMgr.instance:free()
    PluginUpdateMgr.instance = nil
    PluginKeyListener.dropHotkeys()
    globals_state = "down"
end

--
-- Initial code execution upon plugin load
--

initGlobals()

--
-- KOReader hook: called on every ui app switch (file manager, reader)
--
function ScreenLockPinPlugin:init()
    -- make sure to re-init globals if plugin was stopped at some point
    initGlobals()

    logger.dbg("ScreenLockPin: plugin init (ui instance)")

    self.ui.menu:registerToMainMenu({
        addToMainMenu = function(_, menu_items)
            logger.dbg("ScreenLockPin: adding menu items")
            for key, menu in pairs(pluginMenu.menus) do menu_items[key] = menu end
        end
    })
end

-- KOReader dispatcher actions (registered in ScreenLockPinPlugin:init)

function ScreenLockPinPlugin:onEnableLockScreen()
    self.public_api:enable("event")
    Notification:notify(_("Lock Screen Enabled."), Notification.SOURCE_DISPATCHER)
    return true
end

function ScreenLockPinPlugin:onDisableLockScreen()
    self.public_api:disable("event")
    Notification:notify(_("Lock Screen Disabled."), Notification.SOURCE_DISPATCHER)
    return true
end

function ScreenLockPinPlugin:onDisableNextLockScreen()
    if self.public_api:disableNext("event") then
        Notification:notify(_("Next Lock Screen will be skipped."), Notification.SOURCE_DISPATCHER)
    else
        Notification:notify(_("Lock Screen skip revoked."), Notification.SOURCE_DISPATCHER)
    end
    return true
end

function ScreenLockPinPlugin:onToggleLockScreenEnabled()
    if pluginSettings.getEnabled() then
        self:onDisableLockScreen()
    else
        self:onEnableLockScreen()
    end
    return true
end

function ScreenLockPinPlugin:onLockScreen()
    self.public_api:lock("event")
    return true
end

function ScreenLockPinPlugin:onUnlockScreen()
    self.public_api:unlock("event")
    return true
end

-- KOReader plugin hooks (on plugin disable)

function ScreenLockPinPlugin:stopPlugin()
    if globals_state ~= "up" then return end
    pluginRegistry:callHook("onDisable", { cause = "plugin-stop" })
    freeGlobals()
    return true
end

function ScreenLockPinPlugin:deletePluginSettings()
    logger.dbg("ScreenLockPin: deleting plugin settings")
    pluginSettings.dropAll()
    PluginUpdateMgr.dropPluginCache()
end

-- KOReader plugin hooks

function ScreenLockPinPlugin:onClose()
    logger.dbg("ScreenLockPin: plugin teardown (instance)")
end

function ScreenLockPinPlugin:onSuspend()
    if not lockscreenCtrl.isActive() then
        last_suspend_ts = os.time()
        logger.dbg("ScreenLockPin: suspend timestamp", last_suspend_ts)
    end
end

local function isShortSuspend()
    local threshold = pluginSettings.getShortSuspendThreshold()
    if threshold == 0 then return false end
    local elapsed = os.difftime(os.time(), last_suspend_ts)
    if elapsed >= 0 and elapsed <= threshold then
        logger.dbg("ScreenLockPin: detected short suspend [" .. elapsed .. " seconds] below threshold (" .. threshold .. " seconds)")
        return true
    end
    return false
end

function ScreenLockPinPlugin:onResume()
    if not pluginSettings.shouldLockOnWakeup() then
        PluginUpdateMgr.instance:ping()
        return
    end
    -- make sure to use up disable next with higher priority than other disables
    local tmp_disabled = pluginSettings.useDisableNext()
    if not tmp_disabled and not pluginSettings.getEnabled() then
        PluginUpdateMgr.instance:ping()
        return
    end
    if tmp_disabled or isShortSuspend() then
        lockscreenCtrl.skipLock()
        -- no update manager ping as those temporary disables suggest the user doesn't want any
        -- disruptions
        return
    end
    -- we hijacked the screensaver_delay (property of ui/screensaver.lua)
    -- any unknown values will be interpreted as "tap to exit from screensaver"
    -- this enables us to create a lock screen first before closing the
    -- screensaver. We get the responsibility to close the widget later…
    lockscreenCtrl.showOrClearLockScreen("resume")
end

-- Wire keyboard related hooks

ScreenLockPinPlugin.onPhysicalKeyboardConnected = PluginKeyListener.rewireHotkeys
ScreenLockPinPlugin.onPhysicalKeyboardDisconnected = PluginKeyListener.rewireHotkeys

--

return ScreenLockPinPlugin
