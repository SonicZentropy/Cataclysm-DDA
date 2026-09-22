local boyd = require("boyd")

local content_charm = require("content.example_charm")
local content_items = require("content.items_and_tools")
local content_crafting = require("content.recipes_and_crafting")
local content_monsters = require("content.monsters_and_ai")
local content_mutations = require("content.mutations_and_traits")
local content_magic = require("content.magic_and_spells")
local content_env = require("content.environment_and_emissions")

local behaviour = require("runtime.behaviour")
local tonic = require("runtime.nano_tonic")
local combat = require("runtime.combat_and_hooks")
local probe = require("runtime.hook_probe")

-- boyd.mod stages content and registers callbacks for you.  No handler table,
-- no string ids: callbacks are passed as plain Lua functions.
local mod = boyd.mod {
    id = "Lua_Example_Mod",
    name = "Lua Example Mod",
}

behaviour.configure(mod)
tonic.configure(mod)

-- Content systems.  Each register() uses mod:item / mod:recipe / ... and binds
-- behaviour functions directly.
content_charm.register(mod, behaviour)
content_items.register(mod, behaviour, tonic)
content_crafting.register(mod)
content_monsters.register(mod, behaviour)
content_mutations.register(mod, behaviour)
content_magic.register(mod, behaviour)
content_env.register(mod, behaviour)

-- Lifecycle events and native hooks take functions directly.
mod:event("world_ready", behaviour.world_ready)
mod:event("game:character_gains_effect", tonic.gained_effect)
-- Higher priority runs first; the default (0) hook observes the counter set
-- by the priority hook.
mod:hook("on_craft_result", combat.on_craft_result_priority, { priority = 10 })
mod:hook("on_craft_result", combat.on_craft_result)
mod:hook("on_creature_melee_attacked", combat.on_melee_attacked)

-- Permanent probe: subscribe to every native hook so an in-game session can
-- confirm the engine dispatches them (see the codex Live State Inspector).
probe.configure(mod)
