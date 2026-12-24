--!nonstrict
-- Engine manifest: the single runtime view of build metadata, protocol and capabilities.
-- Data comes from the vela_core native plugin (baked in at build time by VelaExtension.cmake).
-- This is what `vela-engine --info` prints and what future Vela Studio / Vela Hub rely on.

local json = require('vela.json')

local manifest = {}

local ok, result = pcall(require, 'vela_core')
manifest.core = if ok then result else nil
manifest.coreError = if ok then nil else tostring(result)

local function lovrVersion(): string
  local major, minor, patch = lovr.getVersion()
  return string.format('%d.%d.%d', major, minor, patch)
end

function manifest.get(): { [string]: any }
  local core = manifest.core
  local info: { [string]: any } = {
    lovrVersion = lovrVersion(),
    os = lovr.system and lovr.system.getOS() or nil,
  }

  if core then
    info.engineVersion = core.version
    info.versionBase = core.versionBase
    info.channel = core.channel
    info.apiVersion = core.apiVersion
    info.protocolVersion = core.protocolVersion
    info.capabilities = core.capabilities
    info.gitCommit = core.gitCommit
    info.lovrCommit = core.lovrCommit
    info.platform = core.platform
    info.buildDate = core.buildDate
  else
    info.engineVersion = 'unknown'
    info.error = 'vela_core native plugin failed to load: ' .. tostring(manifest.coreError)
  end

  return info
end

function manifest.hasCapability(name: string): boolean
  local core = manifest.core
  return core ~= nil and core.hasCapability(name)
end

function manifest.toJson(indent: string?): string
  return json.encode(manifest.get(), indent)
end

return manifest
