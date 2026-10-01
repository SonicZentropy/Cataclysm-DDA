-- Judgment Day: soft, optional integration with MindOverMatter and Xedra
-- Evolved.  The mod is fully playable without them; their content and monster
-- ids are only referenced when the corresponding mod is active.

local boyd = require("boyd")

local integration = {}

local MOM = "mindovermatter"
local XEDRA = "xedra_evolved"

local cached = nil

local function detect()
    local mods = boyd.services.gameplay.mods
    return {
        mom = mods.is_loaded(MOM) == true,
        xedra = mods.is_loaded(XEDRA) == true,
    }
end

-- Re-detect once per session; mod sets do not change mid-world.
function integration.flags()
    if cached == nil then
        cached = detect()
    end
    return cached
end

function integration.has_mom()
    return integration.flags().mom
end

function integration.has_xedra()
    return integration.flags().xedra
end

function integration.has_psionics()
    return integration.has_mom()
end

function integration.configure(_mod)
    -- No handlers or content required; detection is lazy and read-only.
end

return integration
