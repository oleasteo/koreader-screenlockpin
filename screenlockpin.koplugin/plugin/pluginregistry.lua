local logger = require("logger")

local pluginSettings = require("plugin/settings")

local PluginRegistry = {
  registry = {},
  on_registry_change = {},
}

function PluginRegistry:_onRegistryChange()
  for _,fn in ipairs(self.on_registry_change) do fn() end
end

function PluginRegistry:add(plugin, force)
  assert(type(plugin) == "table", "Plugin must be a table")
  assert(type(plugin.id) == "string", "plugin.id must be a unique string")
  assert(type(plugin.name) == "string", "plugin.name must be a string")
  if not force then assert(self.registry[plugin.id] == nil, "A plugin with id '" .. plugin.id .. "' is already registered") end
  self.registry[plugin.id] = plugin
  logger.dbg("ScreenLockPin: Added plugin:", plugin.id)
  if pluginSettings.isPluginEnabled(plugin.id) then
    self:_callHookOn(plugin, "onEnable", { cause = "init" })
  end
  self:_onRegistryChange()
end

function PluginRegistry:remove(pluginOrId, force)
  local id = pluginOrId
  if type(id) ~= "string" then
    assert(type(pluginOrId) == "table", "Parameter must be the plugin or plugin ID")
    id = pluginOrId.id
    assert(type(id) == "string", "plugin.id must be a string")
  end
  if not force then assert(self.registry[id] ~= nil, "No such plugin registered") end
  self.registry[id] = nil
  logger.dbg("ScreenLockPin: Removed plugin:", id)
  self:_onRegistryChange()
end

function PluginRegistry:has(pluginOrId)
  if type(pluginOrId) == "string" then return self.registry[pluginOrId] ~= nil end
  local plugin = pluginOrId
  assert(type(plugin) == "table", "Parameter must be the plugin or plugin ID")
  assert(type(plugin.id) == "string", "plugin.id must be a string")
  return self.registry[plugin.id] == plugin
end

function PluginRegistry:isActive(pluginOrId)
  if type(pluginOrId) == "string" then
    local id = pluginOrId
    return self.registry[id] ~= nil and pluginSettings.isPluginEnabled(id)
  end
  local plugin = pluginOrId
  assert(type(plugin) == "table", "Parameter must be the plugin or plugin ID")
  assert(type(plugin.id) == "string", "plugin.id must be a string")
  return self.registry[plugin.id] == plugin and pluginSettings.isPluginEnabled(plugin.id)
end

function PluginRegistry:_callHookOn(plugin, name, ...)
  local hook = plugin[name]
  if type(hook) ~= "function" then return end
  logger.dbg("ScreenLockPin: Running hook " .. name .. " of plugin " .. plugin.id)
  return hook(...)
end

function PluginRegistry:togglePluginEnabled(id)
  local bool = not pluginSettings.isPluginEnabled(id)
  local plugin = self.registry[id]
  if not bool and not plugin then return end
  pluginSettings.setPluginEnabled(id, bool)
  self:_callHookOn(plugin, bool and "onEnable" or "onDisable", { cause = "toggle" })
end

function PluginRegistry:callHook(name, ...)
  assert(string.sub(name, 1, 2) == "on", "Hook name must start with 'on'")
  for id,plugin in pairs(self.registry) do
    if pluginSettings.isPluginEnabled(id) then
      local ret = self:_callHookOn(plugin, name, ...)
      if ret == false then break end
    end
  end
end

function PluginRegistry:scanHook(name, data)
  assert(string.sub(name, 1, 4) == "scan", "Hook name must start with 'scan'")
  for id,plugin in pairs(self.registry) do
    if pluginSettings.isPluginEnabled(id) then
      data = self:_callHookOn(plugin, name, data) or data
    end
  end
  logger.dbg("ScreenLockPin: Hook result of " .. name .. ":", tostring(data.ret))
  return data.ret
end

return PluginRegistry
