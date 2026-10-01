-- Judgment Day: persistent quest state.
--
-- All values live in the world scope under the `jd_` prefix.  The quest is a
-- single world-scoped storyline, so character-local state is deliberately not
-- used here.

local boyd = require("boyd")

local state = {}

-- Acts -----------------------------------------------------------------------
state.ACT_INACTIVE = 0
state.ACT_ALIGNMENT = 1
state.ACT_ANCHORS = 2
state.ACT_BREACH = 3
state.ACT_RESOLVED = 4

-- Anchors (bit flags) --------------------------------------------------------
state.ANCHOR_HUB = 1
state.ANCHOR_LIXA = 2
state.ANCHOR_EXODII = 4
state.ANCHOR_BALTHAZAR = 8
state.ANCHOR_OCEAN = 16
state.ANCHOR_ALL = 31

-- Endings --------------------------------------------------------------------
state.ENDING_NONE = 0
state.ENDING_IRON_CROWN = 1
state.ENDING_HORIZON = 2
state.ENDING_EXODUS = 3
state.ENDING_QUIET_COAST = 4

local function key(name)
    return "jd_" .. name
end

function state.get(name, fallback)
    return boyd.state.world.get(key(name), fallback)
end

function state.set(name, value)
    boyd.state.world.set(key(name), value)
end

function state.act()
    return state.get("act", state.ACT_INACTIVE)
end

function state.set_act(value)
    state.set("act", value)
end

function state.rift()
    return state.get("rift", 0)
end

function state.add_rift(delta)
    local value = state.rift() + delta
    if value < 0 then
        value = 0
    elseif value > 100 then
        value = 100
    end
    state.set("rift", value)
    return value
end

function state.anchors()
    return state.get("anchors", 0)
end

function state.claim_anchor(bit)
    state.set("anchors", state.anchors() | bit)
end

function state.has_anchor(bit)
    return (state.anchors() & bit) == bit
end

local ANCHOR_BITS = {
    state.ANCHOR_HUB,
    state.ANCHOR_LIXA,
    state.ANCHOR_EXODII,
    state.ANCHOR_BALTHAZAR,
    state.ANCHOR_OCEAN,
}

function state.anchor_count()
    local a = state.anchors()
    local count = 0
    for _, flag in ipairs(ANCHOR_BITS) do
        if (a & flag) == flag then
            count = count + 1
        end
    end
    return count
end

function state.all_anchors()
    return state.has_anchor(state.ANCHOR_ALL)
end

function state.ending()
    return state.get("ending", state.ENDING_NONE)
end

function state.set_ending(value)
    state.set("ending", value)
end

function state.configure(_mod)
    -- Reserved for future persisted handlers; state itself needs no handlers.
end

function state.world_ready(_event)
    if state.get("initialized", false) then
        return
    end
    state.set("initialized", true)
    state.set_act(state.ACT_ALIGNMENT)
    state.set("rift", 0)
    state.set("anchors", 0)
    state.set_ending(state.ENDING_NONE)
    boyd.services.message(
        "Judgment Day: the stormfront is restless. Three voices are listening.")
end

return state
