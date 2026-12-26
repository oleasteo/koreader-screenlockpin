local logger = require("logger")

local PluginRegistry = {
  registry = {},
}

function PluginRegistry:add(plugin, force)
  assert(type(plugin) == "table", "Plugin must be a table")
  assert(type(plugin.id) == "string", "plugin.id must be a unique string")
  assert(type(plugin.name) == "string", "plugin.name must be a string")
  if not force then assert(self.registry[plugin.id] == nil, "A plugin with id '" .. plugin.id .. "' is already registered") end
  self.registry[plugin.id] = plugin
  logger.dbg("ScreenLockPin: Added plugin:", plugin.id)
end

function PluginRegistry:remove(pluginOrId, force)
  if type(pluginOrId) == "string" then
    local id = pluginOrId
    if not force then assert(self.registry[id] ~= nil, "No such plugin registered") end
    self.registry[id] = nil
    logger.dbg("ScreenLockPin: Removed plugin:", id)
    return
  end
  local plugin = pluginOrId
  assert(type(plugin) == "table", "Parameter must be the plugin or plugin ID")
  assert(type(plugin.id) == "string", "plugin.id must be a string")
  local id = plugin.id
  if not force then assert(self.registry[id] ~= nil, "No such plugin registered") end
  self.registry[id] = nil
  logger.dbg("ScreenLockPin: Removed plugin:", id)
end

function PluginRegistry:has(pluginOrId)
  if type(pluginOrId) == "string" then return self.registry[pluginOrId] ~= nil end
  local plugin = pluginOrId
  assert(type(plugin) == "table", "Parameter must be the plugin or plugin ID")
  assert(type(plugin.id) == "string", "plugin.id must be a string")
  return self.registry[plugin.id] == plugin
end

function PluginRegistry:callHook(name, ...)
  assert(string.sub(name, 1, 2) == "on", "Hook name must start with 'on'")
  for id,plugin in pairs(self.registry) do
    local hook = plugin[name]
    if type(hook) ~= "function" then goto continue end
    logger.dbg("ScreenLockPin: Running hook " .. name .. " of plugin " .. id)
    local ret = hook(...)
    if ret == false then break end
    ::continue::
  end
end

function PluginRegistry:scanHook(name, data)
  assert(string.sub(name, 1, 4) == "scan", "Hook name must start with 'scan'")
  for id,plugin in pairs(self.registry) do
    local hook = plugin[name]
    if type(hook) ~= "function" then goto continue end
    logger.dbg("ScreenLockPin: Running hook " .. name .. " of plugin " .. id)
    data = hook(data)
    ::continue::
  end
  logger.dbg("ScreenLockPin: Hook result of " .. name .. ":", tostring(data.ret))
  return data.ret
end

return PluginRegistry
