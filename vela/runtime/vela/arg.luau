--!nonstrict
-- Vela Engine command line. Replaces LÖVR's nogame CLI while keeping the same contract with
-- LÖVR's unmodified boot.lua: lovr.arg(arg) returns 'quit' to exit, or a function(conf) that
-- runs after conf is loaded. arg[0] is left pointing at the project to run (if any).

local state = require('vela.state')
local manifest = require('vela.manifest')

local OPTIONS = {
  { key = 'help', short = '-h', long = '--help', help = 'Show help and exit' },
  { key = 'version', short = '-v', long = '--version', help = 'Show version and exit' },
  { key = 'info', long = '--info', help = 'Print the engine manifest as JSON and exit (for Hub/Studio)' },
  { key = 'selftest', long = '--selftest', help = 'Run headless engine self-checks and exit (code 0 = pass)' },
  { key = 'console', long = '--console', help = 'Attach a console window (Windows)' },
  { key = 'debug', long = '--debug', help = 'Enable debugging checks and logging' },
  { key = 'watch', short = '-w', long = '--watch', help = 'Watch project files and restart on change' },
}

local function openConsole()
  local ok, system = pcall(require, 'lovr.system')
  if ok and system then
    system.openConsole()
  end
end

local function printHelp()
  local lines = {
    'usage: vela-engine [options] [<project>]',
    '',
    'options:',
  }
  for _, option in ipairs(OPTIONS) do
    local names = if option.short then option.short .. ', ' .. option.long else '    ' .. option.long
    table.insert(lines, string.format('  %-18s %s', names, option.help))
  end
  table.insert(lines, '')
  table.insert(lines, '<project> can be a folder containing main.luau (or main.lua), a Luau/Lua file, or a zip archive.')
  table.insert(lines, 'Tip: --info and --selftest write to stdout; add --console to view them in a terminal.')
  print(table.concat(lines, '\n'))
end

local function printVersion()
  local info = manifest.get()
  print(string.format('Vela Engine %s (%s) - LÖVR %s', info.engineVersion, info.channel or 'unknown', info.lovrVersion))
end

-- Upstream boot.lua only pairs conf.luau with main.lua, so a Luau project that ships
-- main.luau + conf.luau would not get its conf applied. Load it here if boot skipped it.
local function applyProjectConf(conf)
  if lovr.conf ~= nil then
    return
  end
  local fs = lovr.filesystem
  local mainDir = fs.getRealDirectory('main.luau') or fs.getRealDirectory('main.lua')
  local confDir = fs.getRealDirectory('conf.luau') or fs.getRealDirectory('conf.lua')
  if mainDir and confDir and mainDir == confDir then
    require('conf')
    if lovr.conf then
      lovr.conf(conf)
    end
  end
end

-- boot.lua calls lovr.filesystem.setIdentity() right after loading conf but before the CLI hook
-- runs, and the identity can only be set once. Defer that call so the hook can still adjust
-- conf.identity (Vela default identity, or a project conf.luau loaded above).
local function deferSetIdentity(): () -> ()
  local fs = lovr.filesystem
  local realSetIdentity = fs.setIdentity
  fs.setIdentity = function() end
  return function()
    fs.setIdentity = realSetIdentity
  end
end

-- VR support is compiled out of Vela builds by default; don't ask boot.lua to load it.
local function disableMissingModules(conf)
  if conf.modules.headset and not pcall(require, 'lovr.headset') then
    conf.modules.headset = false
  end
end

function lovr.arg(arg)
  local flags = state.flags
  local shift: number? = nil

  for i, argument in ipairs(arg) do
    if string.sub(argument, 1, 1) == '-' then
      for _, option in ipairs(OPTIONS) do
        if argument == option.short or argument == option.long then
          flags[option.key] = true
          break
        end
      end
    else
      shift = i
      break
    end
  end

  -- Shift arguments so arg[0] is the project path (same convention as LÖVR's CLI)
  local offset = shift or (#arg + 1)
  for i = 0, #arg do
    arg[i - offset], arg[i] = arg[i], nil
  end

  if flags.console or flags.help or flags.version then
    openConsole()
  end

  if flags.help then
    printHelp()
    return 'quit'
  end

  if flags.version then
    printVersion()
    return 'quit'
  end

  if flags.info then
    print(manifest.toJson())
    return 'quit'
  end

  if flags.selftest then
    -- Always test the built-in runtime headlessly, never a project
    state.mode = 'selftest'
    arg[0] = nil
    return function(conf)
      conf.window = nil
      conf.modules.graphics = false
      conf.modules.audio = false
      conf.modules.headset = false
    end
  end

  state.mode = 'run'
  state.project = arg[0]
  local restoreSetIdentity = deferSetIdentity()

  return function(conf)
    restoreSetIdentity()

    if state.project then
      applyProjectConf(conf)
    else
      conf.identity = 'vela-engine'
      if conf.window then
        conf.window.title = 'Vela Engine'
        conf.window.resizable = true
      end
    end

    lovr.filesystem.setIdentity(conf.identity, conf.saveprecedence)
    disableMissingModules(conf)

    if flags.debug then
      conf.audio.debug = true
      conf.graphics.debug = true
      conf.headset.debug = true
    end

    if flags.watch then
      lovr.filesystem.watch()
    end
  end
end
