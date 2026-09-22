local boyd = require("boyd")
local tonic = {}
local state = boyd.state.character
local effect_name = "lua_first_nano_recovery"
local mod_ref = nil

local function value(result)
    assert(result.ok, "Nano-tonic native operation failed")
    return result.value
end

function tonic.configure(mod)
    mod_ref = mod
    -- Persisted task handlers must be registered at load, not only on first use.
    mod:handler("lua_first_task_tonic_tick", tonic.tick, 1)
end

function tonic.use(context)
    local now = boyd.services.time.snapshot().turn
    if state.get("tonic_ready_at", 0) > now then
        context:message("The nano-tonic is still cooling down.")
        return 0
    end
    local consumed = boyd.services.inventory.consume(context.character,
        boyd.services.types.id("item", "lua_first_cleanwater_cell"), 1)
    if not consumed.ok then
        context:message("The nano-tonic needs a purification capacitor cell.")
        return 0
    end
    state.set("tonic_ready_at", now + 60)
    state.set("tonic_active", true)
    value(boyd.services.effects.add(context.character,
        boyd.services.types.id("effect", effect_name), boyd.services.time.duration(31, "turn")))
    -- Schedule the pulse chain directly from the use handler.  This keeps the
    -- chain independent of the effect-gained event, which is demonstrated
    -- separately by tonic.gained_effect below.  A leftover task from an
    -- interrupted chain is harmless: tonic.tick ignores any task whose id no
    -- longer matches the stored tonic_task.
    state.set("tonic_task", mod_ref:after(10, "lua_first_task_tonic_tick", tonic.tick,
        { remaining = 3 }, { version = 1, scope = "character", actor = context.character }))
    context:message("The nano-tonic starts three recovery pulses. One capacitor cell consumed.")
    return 0
end

-- Demonstrates the native game event bus: counts recovery-effect gains.
function tonic.gained_effect(event)
    if event.data.effect == effect_name then
        state.set("tonic_events", state.get("tonic_events", 0) + 1)
    end
end

function tonic.tick(task)
    if state.get("tonic_task", 0) ~= task.id then
        return
    end
    state.set("tonic_task", 0)
    if task.actor == nil then
        state.set("tonic_active", false)
        return
    end
    local pulse = 4 - task.payload.remaining
    local adjusted = value(boyd.services.characters.adjust(task.actor, {
        stamina = 10000,
        pain = -20,
        focus = 20,
    }))
    local after = adjusted.after
    boyd.services.message(string.format(
        "Nano-recovery pulse %d of 3: stamina %d, focus %d, pain %d.",
        pulse, after.stamina, after.focus, after.pain))
    state.set("lua_first_tonic_ticks", state.get("lua_first_tonic_ticks", 0) + 1)
    if task.payload.remaining > 1 then
        state.set("tonic_task", mod_ref:after(10, "lua_first_task_tonic_tick", tonic.tick,
            { remaining = task.payload.remaining - 1 },
            { version = 1, scope = "character", actor = task.actor }))
    else
        value(boyd.services.effects.remove(task.actor, boyd.services.types.id("effect", effect_name)))
        state.set("tonic_active", false)
        boyd.services.message("The nano-tonic recovery cycle is complete.")
    end
end

return tonic
