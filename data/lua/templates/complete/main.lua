local boyd = require("boyd")
assert(boyd.platform_version == 1,
    "This Mod requires BOYD Lua Platform v1; got " .. tostring(boyd.platform_version))
local behaviour = require("runtime.behaviour")
local token_content = require("content.token")

-- boyd.mod stages content and registers callbacks, so no handler table and no
-- string ids are needed for hooks or events.
local mod = boyd.mod {
    id = __BOYD_LUA_FIRST_MOD_ID__,
    name = "Complete Lua example",
}

-- Content builders stage their definitions and add them once the entry ends.
token_content.register(mod)

-- Lifecycle events take plain functions.
mod:event("world_ready", behaviour.world_ready)

-- Persisted callbacks need a stable name; mod:handler registers one.
mod:handler("activate_example_token", behaviour.activate, 1)
mod:handler("remind", behaviour.remind, 1)
