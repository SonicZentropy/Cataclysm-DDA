local boyd = require("boyd")
assert(boyd.platform_version == 1,
    "This Mod requires BOYD Lua Platform v1; got " .. tostring(boyd.platform_version))
local behaviour = require("runtime.behaviour")
local token_content = require("content.token")

boyd.runtime.handler("activate_cleanwater_token", behaviour.activate, 1)
boyd.runtime.handler("world_ready", behaviour.world_ready, 1)
boyd.runtime.handler("remind", behaviour.remind, 1)
boyd.runtime.on("world_ready", "world_ready")

token_content.register(boyd)
