local content = {}

function content.register(mod, behaviour)
    local fac = mod:monster_faction {
        id = "fac_lua_first_drone",
    }
    fac:attitude("friendly", "fac_lua_first_drone")
    fac:attitude("friendly", "bot")
    fac:attitude("neutral", "human")

    local species = mod:species {
        id = "SPECIES_LUA_TUTORIAL",
    }
    species:flag("ELECTRONIC")
    species:anger("HURT")
    species:fear("FIRE")

    local attack = mod:monster_attack {
        id = "atk_lua_first_purifying_pulse",
        cooldown = 4,
    }
    attack:policy(behaviour.monster_attack_pulse)

    local item_group = mod:item_group {
        id = "ig_lua_first_drone_death_drops",
        kind = "collection",
    }
    item_group:item("scrap", 50)
    item_group:item("battery", 30)

    local harvest = mod:harvest {
        id = "harvest_lua_first_synthetic_drone",
        message = "You carefully salvage the synthetic components.",
        leftovers = "ruined_chunks",
        butchery_requirements = "default",
    }
    harvest:drop {
        output = "scrap",
        category = "flesh",
        base_minimum = 1,
        base_maximum = 3,
        mass_ratio = 0.3,
    }
    harvest:drop {
        output = "battery",
        category = "flesh",
        base_minimum = 1,
        base_maximum = 1,
        mass_ratio = 0.1,
    }

    local patrol = mod:behavior {
        id = "lua_first_ai_goal_patrol",
        goal = "patrol",
    }
    patrol:when(behaviour.ai_should_patrol, "nearby", false)

    local combat = mod:behavior {
        id = "lua_first_ai_goal_combat",
        goal = "combat",
    }
    combat:score(behaviour.ai_combat_utility, "standard")

    local root = mod:behavior {
        id = "lua_first_ai_root",
        strategy = "utility",
    }
    root:child("lua_first_ai_goal_combat")
    root:child("lua_first_ai_goal_patrol")

    local drone = mod:monster {
        id = "mon_lua_first_tutorial_drone",
        name = "tutorial training drone",
        description = "A hovering robotic sphere demonstrating custom Lua monster properties, dynamic attacks, harvest tables, and behavior tree AI.",
        symbol = "d",
        color = "c_cyan",
        default_faction = "fac_lua_first_drone",
        death_drops = "ig_lua_first_drone_death_drops",
        hp = 40,
        speed = 100,
        aggression = 0,
        morale = 100,
        tracking_distance = 5,
        attack_cost = 100,
        melee_skill = 2,
        melee_dice = 1,
        melee_sides = 4,
        dodge = 2,
        vision_day = 30,
        vision_night = 20,
        harvest = "harvest_lua_first_synthetic_drone",
    }
    drone:material("steel", 2)
    drone:species("SPECIES_LUA_TUTORIAL")
    drone:flag("SEES")
    drone:flag("HEARS")
    drone:flag("ELECTRONIC")
    drone:flag("NOHEAD")
    drone:attack("atk_lua_first_purifying_pulse", 4)
    drone:goal("lua_first_ai_root")
end

return content
