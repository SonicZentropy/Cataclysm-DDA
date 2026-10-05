-- Judgment Day: quest instruments.
--
-- The tidal anchor is the first usable device; the remaining components become
-- usable in later milestones.

local ocean = require("runtime.ocean")
local endings = require("runtime.endings")
local sources = require("runtime.sources")

local items = {}

local function simple(mod, id, name, description, symbol, mass, volume, price, material)
    local item = mod:item {
        id = id,
        name = name,
        description = description,
        symbol = symbol,
    }
    item:mass_grams(mass)
    item:volume_ml(volume)
    item:price_cents(price)
    item:material(material, 1)
    return item
end

function items.register(mod)
    simple(mod, "jd_hub_weather_core", "Hub 01 weather core",
        "A shielded HEW data canister. Its readings match the rift's cadence.",
        "*", 400, 250, 4000, "steel")
    simple(mod, "jd_lixa_resonance_map", "LIXA resonance map",
        "A laser-etched plate recording the resonance of the sister array.",
        "~", 300, 200, 4000, "glass")
    simple(mod, "jd_exodii_resonator", "Exodii resonator",
        "A dusty-pink tuning fork of offworld make. It hums near thin places.",
        "/", 500, 300, 6000, "steel")
    simple(mod, "jd_power_governor", "Balthazar power governor",
        "A heavy regulator pulled from the bunker's solar grid.",
        "=", 900, 500, 8000, "steel")
    local anchor = simple(mod, "jd_tidal_anchor", "tidal anchor",
        "A folding resonator array meant to be deployed over open water.",
        "&", 2500, 1500, 12000, "steel")
    anchor:on_use(ocean.deploy, "Deploy tidal anchor")

    local controller = simple(mod, "jd_anchor_controller", "anchor array controller",
        "A handheld terminal that ties the five anchors together. Use it once they "
        .. "are aligned to open the rift.",
        ";", 600, 400, 9000, "steel")
    controller:on_use(endings.use_controller, "Open the rift")

    local reliquary = simple(mod, "jd_anointed_reliquary", "anointed reliquary",
        "A lead-lined reliquary of blessed ash and old blood, carried by the "
        .. "vampire hunters. Anoint a slab in a mortuary after dark and the "
        .. "Anathema will come.",
        "!", 300, 200, 3000, "steel")
    reliquary:on_use(sources.awaken_anathema, "Anoint a slab")

    -- Purchased components for the long-form crafting route.  Each is bought
    -- from the relevant quest NPC for that faction's currency, then combined
    -- with rare parts in an extremely slow, high-skill recipe.
    simple(mod, "jd_hew_interface_module", "HEW interface module",
        "A Hub 01 telemetry module, mated to a salvaged weather-core bus.",
        "@", 250, 150, 2000, "steel")
    simple(mod, "jd_resonance_coupler", "resonance coupler",
        "A PHAVIAN coupler that tunes a laser interferometer to a psionic band.",
        "@", 250, 150, 2000, "steel")
    simple(mod, "jd_exodii_adapter", "Exodii adapter",
        "An offworld adapter ring that lets a mundane resonator hold a rift note.",
        "@", 300, 200, 2500, "steel")
    simple(mod, "jd_arcane_regulator", "arcane regulator",
        "A rune-etched regulator that keeps a bound spirit from boiling a grid.",
        "@", 400, 250, 3000, "steel")
end

return items
