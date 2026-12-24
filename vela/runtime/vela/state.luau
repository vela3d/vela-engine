--!strict
-- Shared boot state between the CLI (vela/arg.luau) and the runtime (vela/init.luau).
-- Modules are cached by require, so every caller gets this same table.

export type Mode = 'run' | 'selftest'

local state = {
  mode = 'run' :: Mode,
  -- Path of the project passed on the command line (nil when running the built-in runtime)
  project = nil :: string?,
  flags = {} :: { [string]: boolean },
}

return state
