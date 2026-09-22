local content = {}

function content.register(mod, behaviour, tonic)
    local codex = mod:item {
        id = "lua_first_dev_codex",
        name = "Lua Modding Codex",
        description = "An interactive field terminal and tutorial codex for boyd Lua Platform v1. Use it to access mod developer tutorials, interactive sandboxes, and runtime state inspectors.",
        symbol = "?",
    }
    codex:mass_grams(150)
    codex:volume_ml(250)
    codex:price_cents(500)
    codex:material("plastic", 1)
    codex:on_use(behaviour.use_codex, "Read developer tutorials and open toolbox")

    local omnitool = mod:item {
        id = "lua_first_omnitool",
        name = "vibro-salvage multitool",
        description = "A high-frequency oscillating cutting and maintenance tool created with Lua Platform v1. Combines high cutting, prying, and butchery qualities.",
        symbol = "/",
    }
    omnitool:mass_grams(450)
    omnitool:volume_ml(350)
    omnitool:price_cents(3500)
    omnitool:material("steel", 2)
    omnitool:quality("CUT", 3)
    omnitool:quality("BUTCHER", 20)
    omnitool:quality("HAMMER", 2)
    omnitool:quality("PRY", 2)
    omnitool:flag("DURABLE_MELEE")
    omnitool:on_use(behaviour.use_omnitool, "Toggle power modes")

    mod:effect_type {
        id = "lua_first_nano_recovery",
        name = "Nano-tonic recovery",
        description = "Three scheduled nano-tonic pulses restore your stamina.",
        maximum_intensity = 1,
    }

    local nano_tonic = mod:item {
        id = "lua_first_nano_tonic",
        name = "purifying nano-tonic",
        description = "A reusable nano-tonic injector. Consumes one purification capacitor cell to restore stamina in three pulses over thirty seconds, with a sixty-second cooldown.",
        symbol = "!",
    }
    nano_tonic:mass_grams(60)
    nano_tonic:volume_ml(50)
    nano_tonic:price_cents(1200)
    nano_tonic:material("glass", 1)
    nano_tonic:on_use(tonic.use, "Inject nano-tonic")

    local cell = mod:item {
        id = "lua_first_cleanwater_cell",
        name = "purification capacitor cell",
        description = "A compact high-density power cell used by clean-water experimental devices.",
        symbol = "=",
    }
    cell:mass_grams(80)
    cell:volume_ml(40)
    cell:price_cents(300)
    cell:material("steel", 1)
end

return content
