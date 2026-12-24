-- LÖVR's boot looks for 'arg.lua' in the fused runtime to set up the command line.
-- This shim just hands off to the real Luau implementation in vela/arg.luau.
require('vela.arg')
