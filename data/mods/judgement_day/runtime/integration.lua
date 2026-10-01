-- Judgment Day: soft, optional integration with other content Mods.
--
-- The Mod is fully playable without any of them.  When one is loaded, the
-- matching quest item is sourced from that Mod's content (a locked location
-- and/or a quest NPC) instead of being granted by the faction claim.
-- Detection is lazy and read-only, cached once per session.

local boyd = require("boyd")

local integration = {}

local MOD_IDS = {
    xedra = "xedra_evolved",
    mom = "mindovermatter",
    magiclysm = "magiclysm",
    arcana = "Arcana",
}

local cached = nil

function integration.flags()
    if cached == nil then
        cached = {}
        for key, id in pairs(MOD_IDS) do
            cached[key] = boyd.services.gameplay.mods.is_loaded(id) == true
        end
    end
    return cached
end

function integration.has(key)
    return integration.flags()[key] == true
end

function integration.has_psionics()
    return integration.has("mom")
end

function integration.configure(_mod)
    -- No handlers or content required.
end

return integration
