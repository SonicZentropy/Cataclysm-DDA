-- Judgment Day: the Rift Index clock.
--
-- A world-scoped recurring task nudges the Rift Index upward while the story
-- is live.  It only emits flavour messages; it never fails the run.

local boyd = require("boyd")
local state = require("runtime.state")

local rift_clock = {}

local INTERVAL_TURNS = 250
local mod_ref = nil

local BANDS = {
    [20] = "The horizon has begun to flicker at the edges.",
    [40] = "Distant thunder rolls without a cloud in the sky.",
    [60] = "The air tastes of copper and rain that is not falling.",
    [80] = "Reality frays in the corners of your vision.",
    [100] = "The rift is ready to open.",
}

function rift_clock.configure(mod)
    mod_ref = mod
    -- Register at load so any restored recurring task still resolves by name.
    mod:handler("jd_rift_tick", rift_clock.tick, 1)
end

-- Persistent tasks are only available after world_ready.  A saved recurring
-- task resumes on load, so only schedule when none is pending.
function rift_clock.on_world_ready(_event)
    if mod_ref == nil then
        return
    end
    if boyd.tasks.next("jd_rift_tick", "world") ~= nil then
        return
    end
    mod_ref:every(INTERVAL_TURNS, "jd_rift_tick", rift_clock.tick, nil,
        { version = 1, scope = "world" })
end

function rift_clock.tick(_task)
    local act = state.act()
    if act == state.ACT_INACTIVE or act == state.ACT_RESOLVED then
        return true
    end

    local gain = 1
    if act == state.ACT_BREACH then
        gain = 3
    end

    local before = state.rift()
    local after = state.add_rift(gain)

    for threshold, text in pairs(BANDS) do
        if before < threshold and after >= threshold then
            boyd.services.message("Judgment Day: " .. text)
        end
    end

    return true
end

return rift_clock
