-- Judgment Day: the Balthazar arc and the Iron Crown ending.
--
-- Balthazar's "infrastructure project" was always breach-harvesting.  The
-- player can hand him the fourth anchor and accept a near-total machine
-- conversion, leading his armies into the new order.  This ending is
-- non-lethal: play continues and a custom end screen fires on eventual death.

local boyd = require("boyd")
local state = require("runtime.state")
local anchors = require("runtime.anchors")

local balthazar = {}

-- Bionics that already exist in core content and are granted by the Exodii
-- exodization path; reusing them keeps the conversion native-compatible.
local IRON_CROWN_IMPLANTS = {
    "bio_power_storage",
    "bio_cable",
    "bio_power_storage_mkII",
}

local function grant(item_id)
    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        boyd.services.inventory.give(
            avatar, boyd.services.types.id("item", item_id), 1)
    end
end

function balthazar.alignment_seen()
    return state.get("balthazar_alignment_seen", false) == true
end

function balthazar.note_alignment()
    if balthazar.alignment_seen() then
        return
    end
    state.set("balthazar_alignment_seen", true)
    state.add_rift(2)
    boyd.services.message(
        "Judgment Day: Balthazar's tone changes. \"You've seen the readings too.\"")
end

function balthazar.has_power_grid()
    return state.has_anchor(state.ANCHOR_BALTHAZAR)
end

function balthazar.claim_power_grid()
    if not anchors.claim(state.ANCHOR_BALTHAZAR) then
        return false
    end
    grant("jd_power_governor")
    anchors.check_complete()
    return true
end

function balthazar.iron_crown_available()
    return balthazar.has_power_grid()
        and state.ending() == state.ENDING_NONE
end

-- Dialogue on_select: accept the power governor.  Returns the follow-up topic.
function balthazar.take_grid(_context)
    if balthazar.has_power_grid() then
        return "jd_balthazar_alignment"
    end
    balthazar.claim_power_grid()
    return "jd_balthazar_grid_sealed"
end

function balthazar.installed_already()
    return state.ending() == state.ENDING_IRON_CROWN
end

-- Commit the Iron Crown ending.  Runs inside a dialogue callback, so native
-- service writes are permitted.  Returns the follow-up flavour topic.
function balthazar.begin_iron_crown(_context)
    if not balthazar.iron_crown_available() then
        return "jd_iron_crown_declined"
    end

    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        for _, id in ipairs(IRON_CROWN_IMPLANTS) do
            local bionic = boyd.services.types.id("bionic", id)
            boyd.services.bionics.grant(avatar, bionic)
        end
    end

    state.set_ending(state.ENDING_IRON_CROWN)
    state.set_act(state.ACT_RESOLVED)
    boyd.services.message(
        "Judgment Day: the bunker lights go amber. Balthazar speaks through you "
        .. "now. The armies of the Iron Crown are yours to lead.")

    return "jd_iron_crown_sealed"
end

function balthazar.configure(mod)
    mod:handler("jd_balthazar_iron_crown", balthazar.begin_iron_crown, 1)
end

return balthazar
