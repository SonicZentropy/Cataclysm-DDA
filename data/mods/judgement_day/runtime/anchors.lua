-- Judgment Day: the Five Anchors.
--
-- Four anchors are recovered from existing sites and factions; the fifth is
-- deployed offshore from a boat the player must build.  Claiming an anchor
-- advances the act when it is the first one taken, and raises the Rift Index.

local boyd = require("boyd")
local state = require("runtime.state")

local anchors = {}

local LABELS = {
    [state.ANCHOR_HUB] = "Hub 01 weather core",
    [state.ANCHOR_LIXA] = "LIXA resonance map",
    [state.ANCHOR_EXODII] = "Exodii resonator",
    [state.ANCHOR_BALTHAZAR] = "Balthazar power governor",
    [state.ANCHOR_OCEAN] = "offshore tidal anchor",
}

local function grant_controller()
    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        boyd.services.inventory.give(
            avatar, boyd.services.types.id("item", "jd_anchor_controller"), 1)
    end
end

-- Claim one anchor.  Safe to call when already claimed; returns whether the
-- claim changed anything.
function anchors.claim(bit)
    if state.has_anchor(bit) then
        return false
    end
    state.claim_anchor(bit)
    if state.act() < state.ACT_ANCHORS then
        state.set_act(state.ACT_ANCHORS)
        grant_controller()
    end
    state.add_rift(5)
    local label = LABELS[bit] or "anchor"
    boyd.services.message(
        "Judgment Day: recovered the " .. label .. " ("
        .. state.anchor_count() .. "/5). The stormfront answers.")
    return true
end

-- Called once all five are held; moves the story into the breach.
function anchors.check_complete()
    if state.all_anchors() and state.act() < state.ACT_BREACH then
        state.set_act(state.ACT_BREACH)
        boyd.services.message(
            "Judgment Day: all five anchors sing in unison. The rift is open.")
    end
end

function anchors.configure(_mod)
    -- Anchor claims are driven by dialogue and events, not scheduled tasks.
end

return anchors
