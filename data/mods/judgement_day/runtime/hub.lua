-- Judgment Day: Hub 01 anchors (HEW weather core + LIXA resonance map).
--
-- Melchior's intercom has been quietly collecting the same readings the player
-- has.  Once the player has proven the pattern (Act II), the Hub will trade
-- its instruments for a place in whatever comes next.

local boyd = require("boyd")
local state = require("runtime.state")
local anchors = require("runtime.anchors")
local sources = require("runtime.sources")

local hub = {}

local function grant(item_id)
    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        boyd.services.inventory.give(
            avatar, boyd.services.types.id("item", item_id), 1)
    end
end

-- When a governing Mod sources this anchor, the item must be brought to the
-- Hub; otherwise the Hub simply hands it over.
local function acquire(bit, item_id, subject)
    local owned = sources.claim(bit)
    if owned == false then
        boyd.services.message(
            "The intercom waits. Bring the " .. subject .. " from "
            .. sources.hint(bit) .. ".")
        return false
    end
    if owned == nil then
        grant(item_id)
    end
    return true
end

function hub.take_core(_context)
    if not state.has_anchor(state.ANCHOR_HUB) then
        if not acquire(state.ANCHOR_HUB, "jd_hub_weather_core", "HEW weather core") then
            return "jd_hub_alignment"
        end
        anchors.claim(state.ANCHOR_HUB)
    end
    anchors.check_complete()
    return "jd_hub_alignment"
end

function hub.take_lixa(_context)
    if not state.has_anchor(state.ANCHOR_LIXA) then
        if not acquire(state.ANCHOR_LIXA, "jd_lixa_resonance_map", "LIXA resonance map") then
            return "jd_hub_alignment"
        end
        anchors.claim(state.ANCHOR_LIXA)
    end
    anchors.check_complete()
    return "jd_hub_alignment"
end

function hub.configure(_mod)
    -- Claims are dialogue-driven; no scheduled tasks.
end

return hub
