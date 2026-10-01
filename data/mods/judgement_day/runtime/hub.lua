-- Judgment Day: Hub 01 anchors (HEW weather core + LIXA resonance map).
--
-- Melchior's intercom has been quietly collecting the same readings the player
-- has.  Once the player has proven the pattern (Act II), the Hub will trade
-- its instruments for a place in whatever comes next.

local boyd = require("boyd")
local state = require("runtime.state")
local anchors = require("runtime.anchors")

local hub = {}

local function grant(item_id)
    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        boyd.services.inventory.give(
            avatar, boyd.services.types.id("item", item_id), 1)
    end
end

function hub.take_core(_context)
    if not state.has_anchor(state.ANCHOR_HUB) then
        if anchors.claim(state.ANCHOR_HUB) then
            grant("jd_hub_weather_core")
        end
    end
    anchors.check_complete()
    return "jd_hub_alignment"
end

function hub.take_lixa(_context)
    if not state.has_anchor(state.ANCHOR_LIXA) then
        if anchors.claim(state.ANCHOR_LIXA) then
            grant("jd_lixa_resonance_map")
        end
    end
    anchors.check_complete()
    return "jd_hub_alignment"
end

function hub.configure(_mod)
    -- Claims are dialogue-driven; no scheduled tasks.
end

return hub
