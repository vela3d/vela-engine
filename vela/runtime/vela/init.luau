--!nonstrict
-- Vela Engine built-in runtime. Runs when the engine starts without a project
-- (or with --selftest). Deliberately minimal: just the Vela logo, centered.

local state = require('vela.state')
local manifest = require('vela.manifest')

if state.mode == 'selftest' then
  function lovr.load()
    local code = require('vela.selftest').run()
    lovr.event.quit(code)
  end
  return
end

local logo = require('vela.logo')

local BACKGROUND = 0x111318
local LOGO_SIZE = 0.17 -- fraction of the smaller window dimension

local logoData = nil

function lovr.load()
  if not lovr.graphics then
    print(string.format('Vela Engine %s - graphics module disabled, nothing to show', manifest.get().engineVersion))
    lovr.event.quit()
    return
  end

  lovr.graphics.setBackgroundColor(BACKGROUND)

  local data, err = logo.load()
  if not data then
    lovr.log('Could not load the Vela logo: ' .. tostring(err), 'warn')
  end
  logoData = data

  if state.project then
    lovr.log(string.format('No main.luau or main.lua found in %q', state.project), 'warn')
  end
end

function lovr.draw(pass)
  if not logoData then
    return
  end
  local width, height = pass:getDimensions()
  pass:setViewPose(1, 0, 0, 0)
  pass:setProjection(1, 'orthographic')
  logo.draw(pass, logoData, width / 2, height / 2, math.min(width, height) * LOGO_SIZE)
end

function lovr.keypressed(key)
  if key == 'escape' then
    lovr.event.quit()
  end
end
