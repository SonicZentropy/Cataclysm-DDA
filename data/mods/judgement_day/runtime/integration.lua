-- Judgment Day: soft, optional integration with MindOverMatter.
--
-- The Mod is fully playable without it; only the psionic flavour line depends
-- on it.  Detection is lazy and read-only, cached once per session.

local boyd = require("boyd")

local integration = {}

local MOM = "mindovermatter"
local cached = nil

function integration.has_psionics()
    if cached == nil then
        cached = boyd.services.gameplay.mods.is_loaded(MOM) == true
    end
    return cached
end

function integration.configure(_mod)
    -- No handlers or content required.
end

return integration
