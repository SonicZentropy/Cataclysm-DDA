-- Judgment Day: entering the breach dimension.
--
-- Once all five anchors are claimed, the rift can be opened from the offshore
-- anchor.  Destination terrain is currently the native default region; the
-- scripted finale (choice hub and endings) layers on top of this later.

local boyd = require("boyd")
local state = require("runtime.state")

local breach = {}

local DIMENSION = "judgement_day_breach"

function breach.available()
    return state.act() == state.ACT_BREACH
        and state.ending() == state.ENDING_NONE
        and state.get("in_breach", false) ~= true
end

function breach.enter(context)
    if state.ending() ~= state.ENDING_NONE then
        context:message("The rift is already resolved.")
        return nil
    end
    if state.act() < state.ACT_BREACH then
        context:message("The five anchors are not yet aligned.")
        return nil
    end

    local result = boyd.services.relocation.travel_to_dimension(
        DIMENSION, {
            npc_travel_filter = "follower",
            take_vehicle = true,
        })
    if result == nil or result.error ~= nil then
        context:message("The rift refuses to open. The breach is not yet reachable.")
        return nil
    end

    state.set("in_breach", true)
    context:message(
        "The sky folds like a struck tent. You are standing in the breach.")
    return nil
end

function breach.configure(_mod)
    -- Entering is driven by the anchor controller once it lands; no task yet.
end

return breach
