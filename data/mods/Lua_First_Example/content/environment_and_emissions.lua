local content = {}

function content.register(mod, behaviour)
    local emission = mod:emission {
        id = "emit_lua_first_purifying_mist",
        field = "fd_smoke",
        intensity = 1,
        quantity = 4,
        chance = 50,
    }
    emission:profile(behaviour.dynamic_mist_profile)
end

return content
