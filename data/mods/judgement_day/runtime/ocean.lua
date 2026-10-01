-- Judgment Day: the fifth anchor, deployed offshore.
--
-- The player must build a boat and cross open salt water.  Deploying the
-- tidal anchor on the ocean surface claims the anchor; deep salt-water
-- terrain only appears at sea, so a successful deployment implies a boat.

local boyd = require("boyd")
local state = require("runtime.state")
local anchors = require("runtime.anchors")

local ocean = {}

-- Salt-water map terrain ids; fresh-water lakes use t_water_* instead.
local OCEAN_TERRAINS = {
    t_swater_dp = true,
    t_swater_sh = true,
    t_saltwater_cube = true,
}

function ocean.on_ocean(position)
    local terrain = boyd.services.gameplay.environment.terrain_id(position)
    return OCEAN_TERRAINS[terrain] == true
end

-- Item-use handler for the tidal anchor.
function ocean.deploy(context)
    if state.ending() ~= state.ENDING_NONE then
        context:message("The rift is already resolved.")
        return 0
    end
    if state.has_anchor(state.ANCHOR_OCEAN) then
        context:message("The tidal anchor is already deployed.")
        return 0
    end
    if not ocean.on_ocean(context.position) then
        context:message(
            "The anchor needs open, salt water beneath you - the ocean, not a lake.")
        return 0
    end
    anchors.claim(state.ANCHOR_OCEAN)
    anchors.check_complete()
    context:message(
        "You drive the anchor into the swell. It sinks until only the antenna "
        .. "remains, singing a note the whole coast can hear.")
    return 0
end

function ocean.configure(_mod)
    -- Deploy is item-driven; no scheduled task is required.
end

return ocean
