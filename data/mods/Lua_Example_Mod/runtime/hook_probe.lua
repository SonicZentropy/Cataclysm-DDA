local boyd = require("boyd")

-- Permanent hook probe.  Every observe hook and every boolean-returning
-- intercept hook is subscribed once so an in-game session proves that the
-- engine dispatches it.  Intercept hooks whose result is not a plain
-- allow/deny boolean are not subscribed here.  Counters are silent by default;
-- enable verbose mode from the codex to also emit a notice per firing.  The
-- probe always returns true so interceptable hooks keep native behaviour.

local probe = {}

local enabled = false
local counts = {}

-- Observe hooks: the return value is ignored by the engine.
local OBSERVE_HOOKS = {
    -- Turn and control
    "on_monster_do_turn", "on_npc_do_turn", "on_control_npc",
    -- Effects
    "on_character_effect", "on_character_effect_added", "on_character_effect_removed",
    "on_mon_effect", "on_mon_effect_added", "on_mon_effect_removed",
    "on_character_reset_stats",
    -- Mutations and bionics
    "on_mutation_processed", "on_mutation_activated", "on_mutation_deactivated",
    "on_bionic_activated", "on_bionic_deactivated", "on_bionic_processed",
    -- Missions, weather, explosions
    "on_mission_start", "on_mission_end",
    "on_weather_changed", "on_weather_updated", "on_explosion_start",
    -- Combat and crafting
    "on_creature_blocked", "on_creature_dodged", "on_creature_performed_technique",
    "on_craft_result", "on_creature_melee_attacked", "on_shoot", "on_throw", "on_mortar_fired",
    -- Spawn, load, death and taming
    "on_creature_spawn", "on_monster_spawn", "on_npc_spawn",
    "on_creature_loaded", "on_monster_loaded", "on_npc_loaded",
    "on_monster_tame", "on_character_death", "on_mon_death",
    -- Lifecycle and world
    "on_game_started", "on_game_load", "on_game_save",
    "on_mapgen_postprocess", "on_npc_interaction", "on_monster_examine_menu_entry",
    -- Dialogue
    "on_dialogue_end",
}

-- Intercept hooks that accept a boolean allow/deny result.  The probe allows.
local INTERCEPT_HOOKS = {
    "on_player_try_move", "on_character_try_move", "on_npc_try_move", "on_monster_try_move",
}

local function record(name)
    counts[name] = (counts[name] or 0) + 1
    if enabled then
        boyd.services.message(string.format("[hook probe] %s #%d", name, counts[name]))
    end
end

local function subscribe(mod, names, return_allow)
    for _, name in ipairs(names) do
        if return_allow then
            -- Intercept hooks interpret the boolean result as allow/deny.
            mod:hook(name, function()
                record(name)
                return true
            end)
        else
            -- Observe hooks are signals: returning a value is an error.
            mod:hook(name, function()
                record(name)
            end)
        end
    end
end

function probe.configure(mod)
    -- Subscribe only when the dedicated probe option is enabled.  Options are
    -- not available at load time, so read the option from a world_ready handler.
    mod:event("world_ready", function()
        local ok, value = pcall(function()
            return boyd.services.options.get("LUA_PLATFORM_HOOK_PROBE")
        end)
        if not ok then
            return
        end
        if value == true or value == "true" then
            subscribe(mod, OBSERVE_HOOKS, false)
            subscribe(mod, INTERCEPT_HOOKS, true)
        end
    end)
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
