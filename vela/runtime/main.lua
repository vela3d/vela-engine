-- LÖVR's boot requires a 'main.lua' in the fused runtime. When no project is given (or the
-- project has no main file) this shim starts Vela's built-in runtime in vela/init.luau.
-- Projects with their own main.luau / main.lua take priority over this file.
require('vela.init')
