local content = {}

function content.register(boyd)
    local emission = boyd.content.Emission {
        id = "emit_lua_first_purifying_mist",
        field = "fd_smoke",
        intensity = 1,
        quantity = 4,
        chance = 50,
    }
    emission:profile("lua_first_dynamic_mist_profile")
    boyd.content.add(emission)
end

return content
