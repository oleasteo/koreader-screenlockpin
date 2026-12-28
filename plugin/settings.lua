local Device = require("device")
local logger = require("logger")

local umath = require("plugin/util/math")
local PluginUpdateMgr = require("plugin/updatemanager")

--
-- Hoisting
--

local isEnabled, hasPin, isScreensaverDelay, shouldLockOnWakeup,
    stashOriginScreensaverDelay, restoreOriginScreensaverDelay,
    storePin

--
-- Init
--

local pluginSettingsKeys = {
    "screenlockpin_button_feedback_mode",
    "screenlockpin_cache",
    "screenlockpin_setup_version",
    "screenlockpin_enabled",
    "screenlockpin_note_mode",
    "screenlockpin_note_text",
    "screenlockpin_note_preview_text",
    "screenlockpin_note_preview_align",
    "screenlockpin_onboot",
    "screenlockpin_onwakeup",
    "screenlockpin_pin",
    "screenlockpin_prevent_screenshots",
    "screenlockpin_frontlight_mode",
    "screenlockpin_ratelimit",
    "screenlockpin_restore_screensaver_delay",
    "screenlockpin_ui_pos_x",
    "screenlockpin_ui_pos_y",
    "screenlockpin_ui_scale",
    "screenlockpin_check_updates_interval",
    "screenlockpin_update_reminder_interval",
    "screenlockpin_short_suspend_threshold",
    "screenlockpin_disable_next",
    "screenlockpin_plugins_state",

    "plugin_updater#screenlockpin:checked_at",
    "plugin_updater#screenlockpin:dismissed_at",
    "plugin_updater#screenlockpin:dismissed",
}

local magic_salt = 59656535

local function decryptPin(enc_pin, stored_salt)
    local salt = umath.bitXor(stored_salt, magic_salt)
    return string.sub(tostring(umath.bitXor((enc_pin - salt), salt)), 2)
end

local function encryptPin(pin, stored_salt)
    local salt = umath.bitXor(stored_salt, magic_salt)
    local pin_num = tonumber("1" .. pin)
    return umath.bitXor(pin_num, salt) + salt
end

local function migrateSettings()
    -- migrate from 2025.10
    if G_reader_settings:has("screenlockpin") then
        -- rename screenlockpin -> screenlockpin_pin
        G_reader_settings:saveSetting("screenlockpin_pin", G_reader_settings:readSetting("screenlockpin"))
        G_reader_settings:delSetting("screenlockpin")
    end
    -- migrate from 2025.10-2 and earlier
    if G_reader_settings:has("screenlockpin_returndelay") then
        -- rename screenlockpin_returndelay -> screenlockpin_restore_screensaver_delay
        G_reader_settings:saveSetting("screenlockpin_restore_screensaver_delay", G_reader_settings:readSetting("screenlockpin_returndelay"))
        G_reader_settings:delSetting("screenlockpin_returndelay")
    end
    -- migrate from 2025.10-3
    if G_reader_settings:has("screenlockpin_version") then
        G_reader_settings:delSetting("screenlockpin_version")
        -- migrate floating ui_scale [0,1] to integer [0,100]
        local uiScale = G_reader_settings:readSetting("screenlockpin_ui_scale")
        if uiScale < 1 then
            G_reader_settings:saveSetting("screenlockpin_ui_scale", math.floor(uiScale * 100))
        end
    end
    -- migrate to 2026.12 (obfuscated pin store)
    local stored_pin = G_reader_settings:readSetting("screenlockpin_pin")
    if type(stored_pin) == "string" then storePin(stored_pin) end
end

local function mergeDefaultSettings()
    if G_reader_settings:hasNot("screenlockpin_enabled") or not hasPin() then
        G_reader_settings:makeFalse("screenlockpin_enabled")
    end
    if G_reader_settings:hasNot("screenlockpin_setup_version") then
        G_reader_settings:saveSetting("screenlockpin_setup_version", hasPin() and 1 or 0)
    end
    if G_reader_settings:hasNot("screenlockpin_ui_scale") then
        G_reader_settings:saveSetting("screenlockpin_ui_scale", 40)
    end
    if G_reader_settings:hasNot("screenlockpin_ui_pos_x") then
        G_reader_settings:saveSetting("screenlockpin_ui_pos_x", 50)
    end
    if G_reader_settings:hasNot("screenlockpin_ui_pos_y") then
        G_reader_settings:saveSetting("screenlockpin_ui_pos_y", 50)
    end
    if G_reader_settings:hasNot("screenlockpin_onboot") then
        G_reader_settings:makeTrue("screenlockpin_onboot")
    end
    if G_reader_settings:hasNot("screenlockpin_onwakeup") then
        G_reader_settings:saveSetting("screenlockpin_onwakeup", Device:canSuspend())
    end
    if G_reader_settings:hasNot("screenlockpin_ratelimit") then
        G_reader_settings:makeTrue("screenlockpin_ratelimit")
    end
    if G_reader_settings:hasNot("screenlockpin_note_mode") then
        G_reader_settings:saveSetting("screenlockpin_note_mode", "disabled")
    end
    if G_reader_settings:hasNot("screenlockpin_note_text") then
        G_reader_settings:saveSetting("screenlockpin_note_text", "")
    end
    if G_reader_settings:hasNot("screenlockpin_note_preview_text") then
        G_reader_settings:saveSetting("screenlockpin_note_preview_text", "")
    end
    if G_reader_settings:hasNot("screenlockpin_note_preview_align") then
        G_reader_settings:saveSetting("screenlockpin_note_preview_align", "center")
    end
    if G_reader_settings:hasNot("screenlockpin_check_updates_interval") then
        G_reader_settings:saveSetting("screenlockpin_check_updates_interval", 0)
    end
    if G_reader_settings:hasNot("screenlockpin_update_reminder_interval") then
        G_reader_settings:saveSetting("screenlockpin_update_reminder_interval", 3600 * 24)
    end
    if G_reader_settings:hasNot("screenlockpin_prevent_screenshots") then
        G_reader_settings:makeTrue("screenlockpin_prevent_screenshots")
    end
    if G_reader_settings:hasNot("screenlockpin_frontlight_mode") then
        G_reader_settings:saveSetting("screenlockpin_frontlight_mode", "off")
    end
    if G_reader_settings:hasNot("screenlockpin_button_feedback_mode") then
        G_reader_settings:saveSetting("screenlockpin_button_feedback_mode", "system")
    end
    if G_reader_settings:hasNot("screenlockpin_short_suspend_threshold") then
        G_reader_settings:saveSetting("screenlockpin_short_suspend_threshold", 0)
    end
    if G_reader_settings:hasNot("screenlockpin_disable_next") then
        G_reader_settings:makeFalse("screenlockpin_disable_next")
    end
    if G_reader_settings:hasNot("screenlockpin_plugins_state") then
        G_reader_settings:saveSetting("screenlockpin_plugins_state", {})
    end
end

local function init()
    logger.dbg("ScreenLockPin: init settings")
    migrateSettings()
    mergeDefaultSettings()
end

--
-- Enable / Disable Plugin
--

function isEnabled()
    return G_reader_settings:readSetting("screenlockpin_enabled")
end

local function enable()
    if isEnabled() or not hasPin() then return false end
    G_reader_settings:saveSetting("screenlockpin_enabled", true)
    if shouldLockOnWakeup() then stashOriginScreensaverDelay() end
end

local function disable()
    if not isEnabled() then return false end
    G_reader_settings:saveSetting("screenlockpin_enabled", false)
    if isScreensaverDelay() then restoreOriginScreensaverDelay() end
end

local function setEnabled(bool)
    if bool then return enable() else return disable() end
end

local function toggleEnabled()
    setEnabled(not isEnabled())
end

local function getSetupVersion()
    return G_reader_settings:readSetting("screenlockpin_setup_version")
end

local function writeSetupVersion()
    G_reader_settings:saveSetting("screenlockpin_setup_version", 1)
end

--
-- Cosmetic Options
--

local function getUiSettings()
    return {
        scale = G_reader_settings:readSetting("screenlockpin_ui_scale"),
        pos_x = G_reader_settings:readSetting("screenlockpin_ui_pos_x"),
        pos_y = G_reader_settings:readSetting("screenlockpin_ui_pos_y"),
    }
end

local function setUiSettings(settings)
    if settings.scale ~= nil then
        G_reader_settings:saveSetting("screenlockpin_ui_scale", settings.scale)
    end
    if settings.pos_x ~= nil then
        G_reader_settings:saveSetting("screenlockpin_ui_pos_x", settings.pos_x)
    end
    if settings.pos_y ~= nil then
        G_reader_settings:saveSetting("screenlockpin_ui_pos_y", settings.pos_y)
    end
end

local function setUiSetting(key, value)
    G_reader_settings:saveSetting("screenlockpin_ui_" .. key, value)
end

local function getNoteSettings()
    return {
        mode = G_reader_settings:readSetting("screenlockpin_note_mode"),
        text = G_reader_settings:readSetting("screenlockpin_note_text"),
        preview_text = G_reader_settings:readSetting("screenlockpin_note_preview_text"),
        preview_align = G_reader_settings:readSetting("screenlockpin_note_preview_align"),
    }
end

local function setNoteMode(mode)
    G_reader_settings:saveSetting("screenlockpin_note_mode", mode)
end

local function setNoteText(text)
    G_reader_settings:saveSetting("screenlockpin_note_text", text)
end

local function setNotePreviewText(text)
    G_reader_settings:saveSetting("screenlockpin_note_preview_text", text)
end

local function setNotePreviewAlign(value)
    G_reader_settings:saveSetting("screenlockpin_note_preview_align", value)
end

--
-- Check for updates
--

local function getCheckUpdateInterval()
    return G_reader_settings:readSetting("screenlockpin_check_updates_interval")
end

local function setCheckUpdateInterval(seconds)
    G_reader_settings:saveSetting("screenlockpin_check_updates_interval", seconds)
    if PluginUpdateMgr.instance then
        PluginUpdateMgr.instance.between_checks = seconds
        PluginUpdateMgr.instance:ping()
    end
end

local function getUpdateReminderInterval()
    return G_reader_settings:readSetting("screenlockpin_update_reminder_interval")
end

local function setUpdateReminderInterval(seconds)
    G_reader_settings:saveSetting("screenlockpin_update_reminder_interval", seconds)
    if PluginUpdateMgr.instance then
        PluginUpdateMgr.instance.between_remind = seconds
        PluginUpdateMgr.instance:ping()
    end
end

--
-- Suppress Button Feedback
--

local function getButtonFeedback()
    return G_reader_settings:readSetting("screenlockpin_button_feedback_mode")
end

local function setButtonFeedback(mode)
    G_reader_settings:saveSetting("screenlockpin_button_feedback_mode", mode)
end

--
-- Prevent screenshots
--

local function getPreventScreenshots()
    return G_reader_settings:readSetting("screenlockpin_prevent_screenshots")
end

local function setPreventScreenshots(bool)
    G_reader_settings:saveSetting("screenlockpin_prevent_screenshots", bool)
end

--
-- Frontlight Control
--

local function getFrontlightMode()
    return G_reader_settings:readSetting("screenlockpin_frontlight_mode")
end

local function setFrontlightMode(mode)
    G_reader_settings:saveSetting("screenlockpin_frontlight_mode", mode)
end

--
-- PIN
--

local function readPin()
    local data = G_reader_settings:readSetting("screenlockpin_pin")
    if data == nil then return nil end
    if type(data) == "string" then return data end
    assert(type(data) == "table", "corrupt data stored (pin)")
    if data._v == 1 then
        assert(type(data.value) == "string", "corrupt data stored (pin.value)")
        return data.value
    end
    assert(data._v == 2, "corrupt data stored (pin._v)")
    assert(type(data.value) == "number", "corrupt data stored (pin.value)")
    assert(type(data.salt) == "number", "corrupt data stored (pin.salt)")
    return decryptPin(data.value, data.salt)
end

function hasPin()
    return readPin() ~= nil
end

function storePin(next_pin)
    local stored_salt = math.random(1000, 99999999)
    -- test encryption + decryption to determine if the obfuscation algorithm works.
    -- for long pin strings (about 10 digits upward), the algorithm doesn't work due to number overflow
    local enc = encryptPin(next_pin, stored_salt)
    local dec = decryptPin(enc, stored_salt)
    if dec == next_pin then
        G_reader_settings:saveSetting("screenlockpin_pin", { _v = 2, salt = stored_salt, value = encryptPin(next_pin, stored_salt) })
        return
    end
    -- fallback plain text store
    logger.dbg("ScreenLockPin: PIN cannot be obfuscated; saving in plain text")
    G_reader_settings:saveSetting("screenlockpin_pin", { _v = 1, value = next_pin })
end

local function setPin(next_pin)
    --logger.dbg("ScreenLockPin: updating PIN to " .. next_pin)
    logger.dbg("ScreenLockPin: updating PIN to [redacted]")
    storePin(next_pin)
    enable()
end

--
-- Persistent cache
--

local function readPersistentCache(key)
    local cache = G_reader_settings:readSetting("screenlockpin_cache") or {}
    if not key then return cache end
    return cache[key]
end

local function writePersistentCache(data)
    G_reader_settings:saveSetting("screenlockpin_cache", data)
end

local function putPersistentCache(key, data)
    local cache = readPersistentCache()
    cache[key] = data
    writePersistentCache(cache)
end

--
-- Lock on wakeup
--

function isScreensaverDelay()
    return G_reader_settings:readSetting("screensaver_delay") == "plugin:screenlockpin"
end

function shouldLockOnWakeup()
    return G_reader_settings:readSetting("screenlockpin_onwakeup")
end

function stashOriginScreensaverDelay()
    if isScreensaverDelay() then return end
    local return_value = G_reader_settings:readSetting("screensaver_delay")
    logger.dbg("ScreenLockPin: enable lock on wakeup (restore value: " .. (return_value or "nil") .. ")")
    G_reader_settings:saveSetting("screenlockpin_restore_screensaver_delay", return_value)
    G_reader_settings:saveSetting("screensaver_delay", "plugin:screenlockpin")
end

function restoreOriginScreensaverDelay()
    if not isScreensaverDelay() then return end
    local return_value = G_reader_settings:readSetting("screenlockpin_restore_screensaver_delay")
    logger.dbg("ScreenLockPin: disable lock on wakeup (restore value: " .. (return_value or "nil -> disable") .. ")")
    G_reader_settings:saveSetting("screensaver_delay", return_value or "disable")
    G_reader_settings:delSetting("screenlockpin_restore_screensaver_delay")
end

local function setLockOnWakeup(bool)
    G_reader_settings:saveSetting("screenlockpin_onwakeup", bool)
    if not isEnabled() then return end
    if bool then
        stashOriginScreensaverDelay()
    else
        restoreOriginScreensaverDelay()
    end
end

local function toggleLockOnWakeup()
    setLockOnWakeup(not shouldLockOnWakeup())
end

--
-- Short Suspend
--

local function getShortSuspendThreshold()
    return G_reader_settings:readSetting("screenlockpin_short_suspend_threshold")
end

local function setShortSuspendThreshold(seconds)
    G_reader_settings:saveSetting("screenlockpin_short_suspend_threshold", seconds)
end

--
-- Lock on boot
--

local function shouldLockOnBoot()
    return G_reader_settings:isTrue("screenlockpin_onboot")
end

local function toggleLockOnBoot()
    return G_reader_settings:toggle("screenlockpin_onboot")
end

--
-- Rate Limiter
--

local function shouldRateLimit()
    return G_reader_settings:isTrue("screenlockpin_ratelimit")
end

--
-- Disable Next Feature
--

local function toggleDisableNext()
    G_reader_settings:toggle("screenlockpin_disable_next")
    return G_reader_settings:readSetting("screenlockpin_disable_next")
end

local function setDisableNext(bool)
    G_reader_settings:saveSetting("screenlockpin_disable_next", bool)
end

local function useDisableNext()
    local bool = G_reader_settings:readSetting("screenlockpin_disable_next")
    if bool then
        logger.dbg("ScreenLockPin: Skip the lock screen due to disable next feature")
        G_reader_settings:makeFalse("screenlockpin_disable_next")
    end
    return bool
end

--
-- Plugin Management
--

local function isPluginEnabled(id)
    local map = G_reader_settings:readSetting("screenlockpin_plugins_state")
    if map[id] == false then return false end
    return true
end

local function setPluginEnabled(id, bool)
    local map = G_reader_settings:readSetting("screenlockpin_plugins_state")
    if bool then map[id] = nil else map[id] = false end
end

--
-- Cleanup
--

local function destruct()
    disable()
    G_reader_settings:delSetting("screenlockpin_pin")
end

local function dropAll()
    for _, key in ipairs(pluginSettingsKeys) do G_reader_settings:delSetting(key) end
end

return {
    init = init,
    hasPin = hasPin,
    destruct = destruct,
    dropAll = dropAll,
    getSetupVersion = getSetupVersion,
    writeSetupVersion = writeSetupVersion,

    getEnabled = isEnabled,
    setEnabled = setEnabled,
    toggleEnabled = toggleEnabled,

    getUiSettings = getUiSettings,
    setUiSettings = setUiSettings,
    setUiSetting = setUiSetting,

    getNoteSettings = getNoteSettings,
    setNoteMode = setNoteMode,
    setNoteText = setNoteText,
    setNotePreviewText = setNotePreviewText,
    setNotePreviewAlign = setNotePreviewAlign,

    getCheckUpdateInterval = getCheckUpdateInterval,
    setCheckUpdateInterval = setCheckUpdateInterval,
    getUpdateReminderInterval = getUpdateReminderInterval,
    setUpdateReminderInterval = setUpdateReminderInterval,

    getButtonFeedback = getButtonFeedback,
    setButtonFeedback = setButtonFeedback,

    getPreventScreenshots = getPreventScreenshots,
    setPreventScreenshots = setPreventScreenshots,

    getFrontlightMode = getFrontlightMode,
    setFrontlightMode = setFrontlightMode,

    readPin = readPin,
    setPin = setPin,

    getShortSuspendThreshold = getShortSuspendThreshold,
    setShortSuspendThreshold = setShortSuspendThreshold,

    toggleDisableNext = toggleDisableNext,
    setDisableNext = setDisableNext,
    useDisableNext = useDisableNext,

    isPluginEnabled = isPluginEnabled,
    setPluginEnabled = setPluginEnabled,

    readPersistentCache = readPersistentCache,
    putPersistentCache = putPersistentCache,

    shouldLockOnBoot = shouldLockOnBoot,
    shouldLockOnWakeup = shouldLockOnWakeup,
    shouldRateLimit = shouldRateLimit,

    toggleLockOnBoot = toggleLockOnBoot,
    toggleLockOnWakeup = toggleLockOnWakeup,
}
