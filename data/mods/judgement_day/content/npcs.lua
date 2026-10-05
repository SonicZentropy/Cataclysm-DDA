-- Judgment Day: a Lua-authored quest NPC for the MindOverMatter route.
--
-- Project PHAVIAN has a technician who survived in the biokinesis microlab.
-- They will sell a resonance coupler for cash; the player crafts the LIXA map
-- from it, or skips all of that by killing "mathematician A57".

local boyd = require("boyd")

local npcs = {}

function npcs.register(mod)
    mod:npc_class {
        id = "NC_JD_PHAVIAN_TECH",
        name = "PHAVIAN technician",
        job_description = "A Project PHAVIAN lab technician, willing to part "
            .. "with spare resonance parts.",
        common = false,
    }

    mod:add(boyd.content.Npc {
        id = "jd_phavian_tech",
        unique_name = "PHAVIAN technician",
        class = "NC_JD_PHAVIAN_TECH",
        faction = "no_faction",
        attitude = 0,
        chat = "jd_mom_tech_topic",
    })
end

return npcs
