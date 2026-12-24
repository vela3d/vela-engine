--!nonstrict
-- Vela Engine built-in runtime. Runs when the engine starts without a project
-- (or with --selftest). This is intentionally tiny: the real engine gets built up from here.

local state = require('vela.state')
local manifest = require('vela.manifest')

if state.mode == 'selftest' then
  function lovr.load()
    local code = require('vela.selftest').run()
    lovr.event.quit(code)
  end
  return
end

local info = manifest.get()

function lovr.load()
  if not lovr.graphics then
    print(string.format('Vela Engine %s - graphics module disabled, nothing to show', info.engineVersion))
    lovr.event.quit()
    return
  end
  lovr.graphics.setBackgroundColor(0x12141a)
end

function lovr.draw(pass)
  local time = lovr.timer.getTime()
  local pulse = .55 + .45 * math.abs(math.sin(time * 1.5))

  pass:setColor(1, 1, 1)
  pass:text('Vela Engine', 0, 1.8, -3, .3)

  pass:setColor(.75, .8, .9)
  pass:text(string.format('%s  (%s)', info.engineVersion, info.channel or 'unknown'), 0, 1.5, -3, .09)

  local status = if manifest.core then 'vela_core loaded' else 'vela_core missing'
  pass:setColor(.55, .6, .7)
  pass:text(string.format('LÖVR %s  |  %s  |  protocol %s', info.lovrVersion, status, tostring(info.protocolVersion)), 0, 1.36, -3, .06)

  if state.project then
    pass:setColor(1, .45, .4)
    pass:text(string.format('No main.luau or main.lua found in %q', state.project), 0, 1.12, -3, .07)
  else
    pass:setColor(.9, .9, .9, pulse)
    pass:text('Run a project with: vela-engine <path-to-project>', 0, 1.12, -3, .07)
  end
end

function lovr.keypressed(key)
  if key == 'escape' then
    lovr.event.quit()
  end
end
