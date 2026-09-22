local content = {}

function content.register(mod, behaviour)
    local magic = mod:magic_type {
        id = "magic_lua_first_cybermancy",
        energy = "mana",
        energy_color = "c_light_blue",
        cannot_cast_message = "Your cybermantic flow is disrupted.",
        failure_cost_fraction = 0.5,
        failure_experience_fraction = 0.25,
    }
    magic:progression(behaviour.magic_level_for_exp, behaviour.magic_exp_for_level)
    magic:casting_experience(behaviour.magic_cast_exp)
    magic:failure_chance(behaviour.magic_fail_chance)
    magic:on_failure(behaviour.magic_on_failure)
end

return content
