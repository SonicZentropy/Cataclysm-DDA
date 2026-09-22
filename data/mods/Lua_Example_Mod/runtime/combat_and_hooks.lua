local boyd = require("boyd")

local hooks = {}

function hooks.on_craft_result(payload)
    if not payload then return end
    local count = boyd.state.character.get("lua_first_crafts_total", 0) + 1
    boyd.state.character.set("lua_first_crafts_total", count)
    -- The priority hook (registered with priority = 10) always runs first.
    boyd.state.character.set("lua_first_craft_priority_saw_total", count)
end

-- Higher priority runs first; see main.lua for the registration.
function hooks.on_craft_result_priority(payload)
    if not payload then return end
    local runs = boyd.state.character.get("lua_first_craft_priority_runs", 0) + 1
    boyd.state.character.set("lua_first_craft_priority_runs", runs)
end

function hooks.on_melee_attacked(payload)
    if not payload then return end
    local hits = boyd.state.character.get("lua_first_melee_encounters", 0) + 1
    boyd.state.character.set("lua_first_melee_encounters", hits)
end

return hooks
