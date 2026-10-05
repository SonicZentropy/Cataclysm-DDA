-- Judgment Day: the long-form crafting route.
--
-- Every faction item, plus the tidal anchor and the ritual reliquary, can be
-- crafted instead of won from a boss.  The catch is the chainmail problem:
-- each recipe is extremely slow, needs a component bought from the quest NPC
-- for that faction's currency, and demands high levels of two crafting skills.

local recipes = {}

local function recipe(mod, id, result, skill, difficulty,
                      secondary_skill, secondary_level, moves)
    local recipe = mod:recipe {
        id = id,
        result = result,
        category = "CC_OTHER",
        subcategory = "CSC_OTHER_OTHER",
        skill = skill,
        difficulty = difficulty,
        duration_moves = moves,
        autolearn = true,
    }
    recipe:requires_skill(secondary_skill, secondary_level)
    return recipe
end

function recipes.register(mod)
    local core = recipe(mod, "jd_craft_hub_weather_core", "jd_hub_weather_core",
        "electronics", 8, "computer", 7, 2500000)
    core:component("jd_hew_interface_module", 1)
    core:component("processor", 2)
    core:component("RAM", 2)
    core:component("transponder", 1)
    core:component("steel_plate", 1)
    core:tool("soldering_iron", 1)
    core:tool("screwdriver", 1)

    local map = recipe(mod, "jd_craft_lixa_resonance_map", "jd_lixa_resonance_map",
        "electronics", 8, "computer", 8, 2500000)
    map:component("jd_resonance_coupler", 1)
    map:component("processor", 2)
    map:component("circuit", 2)
    map:component("glass_sheet", 1)
    map:component("RAM", 1)
    map:tool("soldering_iron", 1)

    local resonator = recipe(mod, "jd_craft_exodii_resonator", "jd_exodii_resonator",
        "electronics", 9, "mechanics", 8, 3000000)
    resonator:component("jd_exodii_adapter", 1)
    resonator:component("processor", 2)
    resonator:component("transponder", 1)
    resonator:component("power_supply", 1)
    resonator:component("steel_plate", 2)
    resonator:tool("soldering_iron", 1)
    resonator:tool("wrench", 1)

    local governor = recipe(mod, "jd_craft_power_governor", "jd_power_governor",
        "electronics", 8, "mechanics", 8, 3000000)
    governor:component("jd_arcane_regulator", 1)
    governor:component("power_supply", 1)
    governor:component("motor", 1)
    governor:component("steel_plate", 2)
    governor:component("lead", 1)
    governor:tool("wrench", 1)
    governor:tool("soldering_iron", 1)

    local anchor = recipe(mod, "jd_craft_tidal_anchor", "jd_tidal_anchor",
        "mechanics", 9, "fabrication", 8, 3500000)
    anchor:component("motor", 2)
    anchor:component("steel_plate", 4)
    anchor:component("cable", 4)
    anchor:component("power_supply", 1)
    anchor:component("medium_battery_cell", 1)
    anchor:tool("wrench", 1)
    anchor:tool("hammer", 1)
    anchor:tool("screwdriver", 1)

    local relic = recipe(mod, "jd_craft_anointed_reliquary",
        "jd_anointed_reliquary", "fabrication", 7, "firstaid", 7, 1500000)
    relic:component("lead", 2)
    relic:component("glass_shard", 2)
    relic:component("chem_ethanol", 2)
    relic:component("ash", 2)
    relic:component("sheet_cotton", 1)
    relic:tool("hammer", 1)
end

return recipes
