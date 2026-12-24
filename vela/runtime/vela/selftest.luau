--!nonstrict
-- Headless engine self-checks used by `vela-engine --selftest`, local builds and CI.
-- Returns a process exit code: 0 when every required check passes.

local manifest = require('vela.manifest')

local selftest = {}

type Result = { name: string, ok: boolean, required: boolean, detail: string? }

local function readBuildManifest(): (string?, string?)
  local fs = lovr.filesystem
  local exe = fs.getExecutablePath()
  if not exe then
    return nil, 'executable path unavailable'
  end
  local dir = string.match(exe, '^(.*)[/\\][^/\\]*$')
  if not dir then
    return nil, 'could not resolve executable directory'
  end
  local mountpoint = '__vela_bin'
  if not fs.mount(dir, mountpoint, true) then
    return nil, 'could not mount ' .. dir
  end
  local contents = fs.read(mountpoint .. '/vela.build.json')
  fs.unmount(dir)
  if not contents then
    return nil, 'vela.build.json not found next to ' .. exe
  end
  return contents, nil
end

function selftest.run(): number
  local results: { Result } = {}

  local function check(name: string, required: boolean, fn: () -> (boolean, string?))
    local ok, passed, detail = pcall(fn)
    if not ok then
      table.insert(results, { name = name, ok = false, required = required, detail = tostring(passed) })
    else
      table.insert(results, { name = name, ok = passed == true, required = required, detail = detail })
    end
  end

  local core = manifest.core

  check('vela_core native plugin loads', true, function()
    return core ~= nil, manifest.coreError
  end)

  check('vela_core.ping() responds', true, function()
    return core ~= nil and core.ping() == 'pong'
  end)

  check('engine version is SemVer', true, function()
    local version = core and core.version or ''
    return string.match(version, '^%d+%.%d+%.%d+') ~= nil, version
  end)

  check('apiVersion and protocolVersion are set', true, function()
    return core ~= nil and type(core.apiVersion) == 'number' and core.apiVersion >= 0
      and type(core.protocolVersion) == 'number' and core.protocolVersion >= 0,
      core and string.format('api=%d protocol=%d', core.apiVersion, core.protocolVersion) or nil
  end)

  check('capabilities include info_manifest and native_plugins', true, function()
    return manifest.hasCapability('info_manifest') and manifest.hasCapability('native_plugins'),
      core and table.concat(core.capabilities, ',') or nil
  end)

  check('manifest encodes to JSON', true, function()
    local encoded = manifest.toJson()
    return string.sub(encoded, 1, 1) == '{' and string.find(encoded, '"protocolVersion"', 1, true) ~= nil
  end)

  check('vela.build.json matches the engine build', true, function()
    local contents, err = readBuildManifest()
    if not contents then
      return false, err
    end
    local version = core and core.version or '?'
    return string.find(contents, '"engineVersion": "' .. version .. '"', 1, true) ~= nil, version
  end)

  check('Luau runtime', true, function()
    return _VERSION == 'Luau', _VERSION
  end)

  check('optional plugin: enet', false, function()
    local ok, err = pcall(require, 'enet')
    return ok, if ok then nil else tostring(err)
  end)

  check('optional plugin: http', false, function()
    local ok, err = pcall(require, 'http')
    return ok, if ok then nil else tostring(err)
  end)

  local failed, warned = 0, 0
  print('Vela Engine self-test')
  print(string.format('  engine %s | LÖVR %s', core and core.version or 'unknown', manifest.get().lovrVersion))
  for _, result in ipairs(results) do
    local tag
    if result.ok then
      tag = 'PASS'
    elseif result.required then
      tag = 'FAIL'
      failed += 1
    else
      tag = 'WARN'
      warned += 1
    end
    local line = string.format('  [%s] %s', tag, result.name)
    if result.detail and result.detail ~= '' then
      line ..= ' (' .. result.detail .. ')'
    end
    print(line)
  end
  print(string.format('Result: %s (%d checks, %d failed, %d warnings)', if failed == 0 then 'PASS' else 'FAIL', #results, failed, warned))

  return if failed == 0 then 0 else 1
end

return selftest
