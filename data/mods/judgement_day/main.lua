local boyd = require("boyd")

assert(boyd.platform_version == 1,
    "Judgment Day requires BOYD Lua Platform v1; got "
    .. tostring(boyd.platform_version))

local state = require("runtime.state")
local integration = require("runtime.integration")
local sources = require("runtime.sources")
local rift_clock = require("runtime.rift_clock")
local anchors = require("runtime.anchors")
local balthazar = require("runtime.balthazar")
local hub = require("runtime.hub")
local exodii = require("runtime.exodii")
local breach = require("runtime.breach")
local endings = require("runtime.endings")
local dialogue = require("runtime.dialogue")
local items = require("content.items")
local recipes = require("content.recipes")
local npcs = require("content.npcs")
local dimension = require("content.dimension")
local epilogues = require("content.epilogues")
local end_screens = require("content.end_screens")

-- boyd.mod stages all content and defers the commit to the end of this entry.
local mod = boyd.mod {
    id = "judgement_day",
    name = "Judgment Day",
    version = "0.1.0",
    dependencies = { "dda" },
}

-- Persisted callbacks are registered by stable name at load time.
state.configure(mod)
integration.configure(mod)
sources.configure(mod)
anchors.configure(mod)
balthazar.configure(mod)
hub.configure(mod)
exodii.configure(mod)
breach.configure(mod)
endings.configure(mod)
rift_clock.configure(mod)
dialogue.configure(mod)

-- Static content.
items.register(mod)
recipes.register(mod)
npcs.register(mod)
dimension.register(mod)
epilogues.register(mod)
end_screens.register(mod, state)

-- Register the breach mapgen handler at load; it is wired to the runtime in
-- world_ready.
dimension.configure(mod)

-- Lifecycle: initialize quest state on a new world, wire the breach mapgen,
-- schedule the Rift Index clock, and re-apply ending epilogues on every load.
mod:event("world_ready", state.world_ready)
mod:event("world_ready", dimension.on_world_ready)
mod:event("world_ready", sources.on_world_ready)
mod:event("world_ready", rift_clock.on_world_ready)
mod:event("world_ready", endings.on_world_ready)
