local _ = require("gettext")
local logger = require("logger")

local pluginSettings = require("plugin/settings")
local pluginRegistry = require("plugin/pluginregistry")
local screensaverUtil = require("plugin/util/screensaverutil")
local lockscreenCtrl = require("plugin/ui/ctrl/lockscreenctrl")

--
-- Public API (for 3rd party plugins)
-- Available as `PluginShare.screen_lock_pin`.
--
-- In addition, a `PluginShare.on_screen_lock_pin_init` can be defined as a list of functions to be called during
-- ScreenLockPin setup (before the first plugin hooks are fired).
--

local ScreenLockPinPublicApi = {}

ScreenLockPinPublicApi.isEnabled = pluginSettings.getEnabled
ScreenLockPinPublicApi.isLocked = lockscreenCtrl.isActive

function ScreenLockPinPublicApi:willLockOnBoot()
    return self:isEnabled() and pluginSettings.shouldLockOnBoot()
end

function ScreenLockPinPublicApi:willLockOnWakeup()
    return self:isEnabled() and pluginSettings.shouldLockOnBoot()
end

function ScreenLockPinPublicApi:enable(cause)
    cause = "api/" .. (cause or "unknown")
    logger.dbg("ScreenLockPin: enable via " .. cause)
    pluginSettings.setEnabled(true)
end

function ScreenLockPinPublicApi:disable(cause)
    cause = "api/" .. (cause or "unknown")
    logger.dbg("ScreenLockPin: disable via " .. cause)
    lockscreenCtrl.unlockScreen(cause)
    pluginSettings.setEnabled(false)
end

function ScreenLockPinPublicApi:disableNext(cause)
    local bool = pluginSettings.toggleDisableNext()
    if bool then
        logger.dbg("ScreenLockPin: set to disable next (via " .. cause .. ")")
    else
        logger.dbg("ScreenLockPin: revoked disable next (via " .. cause .. ")")
    end
    return bool
end

function ScreenLockPinPublicApi:toggleEnabled(cause)
    if pluginSettings.getEnabled() then
        self:disable(cause)
    else
        self:enable(cause)
    end
end

function ScreenLockPinPublicApi:lock(cause)
    cause = "api/" .. (cause or "unknown")
    logger.dbg("ScreenLockPin: lock via " .. cause)
    screensaverUtil.showWhileAwake()
    lockscreenCtrl.showOrClearLockScreen(cause)
end

function ScreenLockPinPublicApi:unlock(cause)
    cause = "api/" .. (cause or "unknown")
    logger.dbg("ScreenLockPin: unlock via " .. cause)
    lockscreenCtrl.unlockScreen(cause)
end

ScreenLockPinPublicApi.plugin = {
    --- Adds a plugin to the plugin registry to be used by ScreenLockPin.
    --- Plugin `scan*` hooks will receive a data table argument that also contains the `ret` return value. They must
    --- return this data argument again; they can modify its contents, especially the `ret` value.
    ---
    --- @param plugin table The plugin to add.
    --- @param plugin.id string A unique ID for the plugin.
    --- @param plugin.name string The plugin name (required), human readable.
    --- @param plugin.description string Plugin description to show the user (menu long tap).
    --- @param plugin.onEnable function|nil Called when the plugin is being enabled.
    --- @param plugin.onDisable function|nil Called when the plugin is being disabled.
    --- @param plugin.onPinValidate function|nil Called whenever a PIN input should be validated.
    --- @param plugin.onCreateLockScreen function|nil Called when the lock screen is created.
    --- @param plugin.onDestroyLockScreen function|nil Called when the lock screen is destroyed.
    --- @param plugin.scanShouldSkipLock function|nil Called to allow plugins to skip the lock screen.
    --- @param force boolean|nil Whether to silently override a plugin with the same ID, if already added.
    register = function(_, plugin, force) pluginRegistry:add(plugin, force) end,
    --- Checks if a given plugin (ID) is in the registry for ScreenLockPin to use.
    --- @param pluginOrId string|table The ID of the plugin or the plugin table to check.
    exists = function(_, pluginOrId) return pluginRegistry:has(pluginOrId) end,
    --- Checks if a given plugin (ID) is in the registry for ScreenLockPin to use and is enabled by the user.
    --- @param pluginOrId string|table The ID of the plugin or the plugin table to check.
    isActive = function(_, pluginOrId) return pluginRegistry:isActive(pluginOrId) end,
    --- Removes a plugin from the registry to not be used by ScreenLockPin anymore.
    --- @param pluginOrId string|table The ID of the plugin or the plugin table to remove.
    --- @param force boolean|nil Whether to silently ignore if the plugin was not found.
    remove = function(_, pluginOrId, force) pluginRegistry:remove(pluginOrId, force) end,
}

return ScreenLockPinPublicApi
