local boyd = require("boyd")
assert(boyd.platform_version == 1,
    "This Mod requires BOYD Lua Platform v1; got " .. tostring(boyd.platform_version))

boyd.runtime.handler("welcome", function()
    boyd.services.message("Lua-first Mod is running.")
end)

boyd.runtime.on("world_ready", "welcome")
