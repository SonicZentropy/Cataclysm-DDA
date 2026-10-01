-- Judgment Day: the Exodii resonator.
--
-- Rubik has seen this pattern across deadlands before.  He will lend the
-- resonator once the player has begun aligning the anchors.

local boyd = require("boyd")
local state = require("runtime.state")
local anchors = require("runtime.anchors")
local sources = require("runtime.sources")

local exodii = {}

local function grant(item_id)
    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        boyd.services.inventory.give(
            avatar, boyd.services.types.id("item", item_id), 1)
    end
end

function exodii.take_resonator(_context)
    if not state.has_anchor(state.ANCHOR_EXODII) then
        local owned = sources.claim(state.ANCHOR_EXODII)
        if owned == false then
            boyd.services.message(
                "Rubik shakes his head. \"No resonator, no deal. Look in "
                .. sources.hint(state.ANCHOR_EXODII) .. ".\"")
            return "jd_exodii_alignment"
        end
        if owned == nil then
            grant("jd_exodii_resonator")
        end
        anchors.claim(state.ANCHOR_EXODII)
    end
    anchors.check_complete()
    return "jd_exodii_alignment"
end

function exodii.configure(_mod)
    -- Claim is dialogue-driven; no scheduled tasks.
end

return exodii
