local boyd = require("boyd")
local tutorial_ui = require("runtime.tutorial_ui")
local tasks_mod = require("runtime.tasks_and_state")
local combat_mod = require("runtime.combat_and_hooks")

local behaviour = {}
local mod_ref = nil

function behaviour.configure(mod)
    mod_ref = mod
    -- Register persisted task handlers at load so saved tasks still resolve.
    mod:handler("lua_first_example_reminder", behaviour.remind, 1)
    tutorial_ui.configure(mod)
end

function behaviour.use_charm(context)
    local uses = boyd.state.character.get("cleanwater_charm_uses", 0) + 1
    boyd.state.character.set("cleanwater_charm_uses", uses)
    context:message("The charm hums.  Lua use count: " .. uses .. ".")
    return 0
end

function behaviour.world_ready(event)
    local dimension = boyd.services.gameplay.environment.dimension()
    assert(boyd.services.gameplay.strings.all_equal({ dimension, dimension }))
    assert(boyd.services.random.int(1, 1) == 1)
    if not boyd.state.world.get("cleanwater_example_initialized", false) then
        boyd.state.world.set("cleanwater_example_initialized", true)
        mod_ref:after(10, "lua_first_example_reminder", behaviour.remind, {
            text = "The clean-water charm remembers this world after loading.",
        }, { version = 1, scope = "world" })
    end
    if event.new_game then
        boyd.services.message(
            "Lua-first bundled example is active in dimension '" .. dimension .. "'.")
    end
end

function behaviour.remind(task)
    local reminders = boyd.state.world.get("cleanwater_example_reminders", 0) + 1
    boyd.state.world.set("cleanwater_example_reminders", reminders)
    if task and task.payload and task.payload.text then
        boyd.services.message(task.payload.text)
    end
end

function behaviour.use_codex(context)
    return tutorial_ui.open_codex_menu(context)
end

function behaviour.use_omnitool(context)
    local modes = { "Standard Salvage", "High-Frequency Vibro", "Nanofilter Pruning" }
    local cur_idx = boyd.state.character.get("omnitool_mode_idx", 1)
    local next_idx = (cur_idx % #modes) + 1
    boyd.state.character.set("omnitool_mode_idx", next_idx)
    context:message("The multitool oscillates: switched to [" .. modes[next_idx] .. "] mode.")
    return 0
end

-- Exported task and policy callbacks
behaviour.monster_attack_pulse = tasks_mod.monster_attack_pulse
behaviour.ai_should_patrol = tasks_mod.ai_should_patrol
behaviour.ai_combat_utility = tasks_mod.ai_combat_utility
behaviour.eval_craft_speed = tasks_mod.eval_craft_speed
behaviour.magic_level_for_exp = tasks_mod.magic_level_for_exp
behaviour.magic_exp_for_level = tasks_mod.magic_exp_for_level
behaviour.magic_cast_exp = tasks_mod.magic_cast_exp
behaviour.magic_fail_chance = tasks_mod.magic_fail_chance
behaviour.magic_on_failure = tasks_mod.magic_on_failure
behaviour.dynamic_mist_profile = tasks_mod.dynamic_mist_profile

-- Exported hook callbacks
behaviour.on_craft_result = combat_mod.on_craft_result
behaviour.on_melee_attacked = combat_mod.on_melee_attacked

return behaviour
