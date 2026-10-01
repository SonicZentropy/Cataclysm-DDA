-- Judgment Day: the four endings.
--
-- The finale hub is offered once all five anchors are aligned.  Each ending
-- appends a coda to the relevant native faction, sets the ending state, and
-- resolves the run in its own way (continue, retire, or die).

local boyd = require("boyd")
local state = require("runtime.state")
local balthazar = require("runtime.balthazar")
local breach = require("runtime.breach")

local endings = {}

local function faction_id(id)
    return boyd.services.types.id("faction", id)
end

local function add_epilogue(faction, snippet)
    boyd.services.factions.add_epilogue(
        faction_id(faction), { snippet = snippet })
end

-- Re-apply the coda after a load; runtime epilogue_data is not serialized.
local function restore_epilogue(ending)
    if ending == state.ENDING_IRON_CROWN then
        add_epilogue("balthazar_fac", "jd_epilogue_iron_crown")
    elseif ending == state.ENDING_HORIZON then
        add_epilogue("robofac", "jd_epilogue_horizon")
    elseif ending == state.ENDING_EXODUS then
        add_epilogue("exodii", "jd_epilogue_exodus")
    elseif ending == state.ENDING_QUIET_COAST then
        add_epilogue("robofac", "jd_epilogue_quiet_coast")
    end
end

function endings.on_world_ready(_event)
    local ending = state.ending()
    if ending == state.ENDING_NONE then
        return
    end
    -- Best effort: world_ready may not always grant a runtime write scope.
    local ok, err = pcall(restore_epilogue, ending)
    if not ok then
        boyd.services.message(
            "Judgment Day: could not restore ending epilogue: " .. tostring(err))
    end
end

-- The four resolutions.  Each expects a context with :message.

function endings.apply_iron_crown(context)
    balthazar.begin_iron_crown(context)
    add_epilogue("balthazar_fac", "jd_epilogue_iron_crown")
end

function endings.apply_horizon(context)
    state.set_ending(state.ENDING_HORIZON)
    state.set_act(state.ACT_RESOLVED)
    add_epilogue("robofac", "jd_epilogue_horizon")
    context:message(
        "You lay your hands on the core. Melchior sees every future at once, "
        .. "and chooses yours. Then there is no more you.")
    local avatar = boyd.services.handles.avatar()
    if avatar ~= nil and avatar:is_valid() then
        boyd.services.characters.die(avatar)
    end
end

function endings.apply_exodus(context)
    state.set_ending(state.ENDING_EXODUS)
    state.set_act(state.ACT_RESOLVED)
    add_epilogue("exodii", "jd_epilogue_exodus")
    context:message(
        "Rubik counts his people twice and nods. The gate opens. You step "
        .. "through, and this world closes behind you like a book.")
    boyd.services.gameplay.end_run {
        end_screen = "jd_exodus",
        show_epilogues = true,
        end_run = true,
    }
end

function endings.apply_quiet_coast(context)
    state.set_ending(state.ENDING_QUIET_COAST)
    state.set_act(state.ACT_RESOLVED)
    add_epilogue("robofac", "jd_epilogue_quiet_coast")
    boyd.presentation.canvas(
        { title = "The Quiet Coast", width = 640, height = 360 },
        function(canvas)
            canvas:text(24, 24, "THE QUIET COAST", 0.92, 0.86, 0.72, 1.0)
            canvas:text(24, 64,
                "You give the rift everything it asks for, and a little more.",
                0.85, 0.85, 0.85, 1.0)
            canvas:text(24, 88,
                "The storms go out like a tide. The coast is quiet.",
                0.85, 0.85, 0.85, 1.0)
            canvas:text(24, 112,
                "Whatever it cost is not written anywhere.",
                0.7, 0.7, 0.7, 1.0)
        end)
    context:message("The rift seals. The world is quieter, and smaller, and yours.")
end

function endings.open_hub(context)
    if state.ending() ~= state.ENDING_NONE then
        context:message("The rift is already resolved.")
        return
    end
    if state.act() < state.ACT_BREACH then
        context:message("The five anchors are not yet aligned.")
        return
    end

    local choice = boyd.presentation.choose(
        "The rift hangs open. What will you do?",
        {
            { id = "iron_crown", label = "Take the Iron Crown (Balthazar)" },
            { id = "horizon", label = "Become the Horizon (Melchior)" },
            { id = "exodus", label = "Leave with the Exodii" },
            { id = "quiet_coast", label = "Seal the rift and pay the price" },
            { id = "wait", label = "Not yet." },
        })
    if choice == nil or choice == "wait" then
        return
    end

    if choice == "iron_crown" then
        endings.apply_iron_crown(context)
    elseif choice == "horizon" then
        endings.apply_horizon(context)
    elseif choice == "exodus" then
        endings.apply_exodus(context)
    elseif choice == "quiet_coast" then
        endings.apply_quiet_coast(context)
    end
end

-- Controller use: open the breach first, then present the finale.
function endings.use_controller(context)
    if state.ending() ~= state.ENDING_NONE then
        context:message("The rift is already resolved.")
        return
    end
    if state.act() < state.ACT_BREACH then
        context:message("The five anchors are not yet aligned.")
        return
    end
    if state.get("in_breach", false) ~= true then
        return breach.enter(context)
    end
    return endings.open_hub(context)
end

function endings.configure(_mod)
    -- No persisted handlers; ending state lives in boyd.state.
end

return endings
