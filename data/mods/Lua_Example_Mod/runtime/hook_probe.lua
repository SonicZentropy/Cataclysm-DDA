local boyd = require("boyd")

-- Permanent hook probe.  Every Platform v1 native hook is subscribed once so an
-- in-game session proves that the engine dispatches it.  Counters are silent by
-- default; enable verbose mode from the codex to also emit a notice per firing.
-- The probe always returns true so interceptable hooks keep native behaviour.

local probe = {}

local enabled = false
local counts = {}

local HOOKS = {
    -- Turn and control
    "on_creature_do_turn", "on_monster_do_turn", "on_npc_do_turn", "on_control_npc",
    -- Effects
    "on_character_effect_added", "on_character_effect",
    "on_monster_effect_added", "on_monster_effect", "on_character_reset_stats",
    -- Mutations and bionics
    "on_mutation_processed", "on_mutation_activated", "on_mutation_deactivated",
    "on_bionic_activated", "on_bionic_deactivated", "on_bionic_processed",
    -- Missions, weather, explosions
    "on_mission_start", "on_mission_end",
    "on_weather_changed", "on_weather_updated", "on_explosion_start",
    -- Movement and combat
    "on_player_try_move", "on_character_try_move", "on_npc_try_move", "on_monster_try_move",
    "on_creature_blocked", "on_creature_dodged", "on_creature_performed_technique",
    "on_craft_result", "on_creature_melee_attacked", "on_shoot", "on_throw", "on_mortar_fired",
    -- Spawn, load, death and taming
    "on_creature_spawn", "on_monster_spawn", "on_npc_spawn",
    "on_creature_loaded", "on_monster_loaded", "on_npc_loaded",
    "on_monster_tame", "on_character_death", "on_mon_death",
}

local function record(name)
    counts[name] = (counts[name] or 0) + 1
    if enabled then
        boyd.services.message(string.format("[hook probe] %s #%d", name, counts[name]))
    end
end

function probe.configure(mod)
    for _, name in ipairs(HOOKS) do
        mod:hook(name, function()
            record(name)
            return true
        end)
    end
end

function probe.toggle()
    enabled = not enabled
    boyd.presentation.notice("[hook probe] verbose mode " ..
        (enabled and "ENABLED (a notice is emitted for every hook firing)" or "disabled"))
end

function probe.report_lines()
    local names = {}
    for name, _ in pairs(counts) do
        names[#names + 1] = name
    end
    table.sort(names)
    if #names == 0 then
        return "[Hook Probe]\n• No subscribed hook has fired yet this session."
    end
    local lines = { "[Hook Probe] (" .. tostring(#names) .. " hooks fired)" }
    for _, name in ipairs(names) do
        lines[#lines + 1] = "• " .. name .. " = " .. tostring(counts[name])
    end
    return table.concat(lines, "\n")
end

return probe
