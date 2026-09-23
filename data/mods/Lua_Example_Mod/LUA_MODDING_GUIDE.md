# boyd Lua Platform — Modding Guide

This is the developer guide for writing Cataclysm-BOYD mods in pure Lua with the
**boyd Lua Platform v1**. It is written for the bundled example mod
(`data/mods/Lua_Example_Mod`) but applies to any Platform mod.

The platform is **Lua-first**: a mod is discovered from a root `main.lua`, and
registers content, callbacks, state, tasks, events and UI through the single
`boyd` API. There is no JSON manifest, no EOC, and no required directory
hierarchy. JSON content can coexist in a "hybrid" mod root, but Lua is the
authoring surface.

> Trust model: Lua mods are executable programs chosen by the player. They get
> the full Lua standard library (`io`, `os`, `debug`, `package`, …) and may load
> external/native modules. The platform does not sandbox them. Only install mods
> you trust.

---

## Table of contents

1. [Quick start](#1-quick-start)
2. [Mod discovery and metadata](#2-mod-discovery-and-metadata)
3. [The `boyd.mod` SDK](#3-the-boydmod-sdk)
4. [Content authoring](#4-content-authoring)
5. [Callbacks and persisted handlers](#5-callbacks-and-persisted-handlers)
6. [Delayed and recurring tasks](#6-delayed-and-recurring-tasks)
7. [Events](#7-events)
8. [Native hooks](#8-native-hooks)
9. [Persistent state](#9-persistent-state)
10. [Presentation and interaction](#10-presentation-and-interaction)
11. [Services reference](#11-services-reference)
12. [Dialogue](#12-dialogue)
13. [Raw API and the string escape hatch](#13-raw-api-and-the-string-escape-hatch)
14. [Debugging](#14-debugging)
15. [Limits and gotchas](#15-limits-and-gotchas)
16. [Cookbook](#16-cookbook)
17. [Appendix: function name index](#17-appendix-function-name-index)
18. [Porting from Cataclysm-BN](#18-porting-from-cataclysm-bn)

---

## 1. Quick start

A minimal mod is one file:

```lua
-- data/mods/My_Mod/main.lua
local boyd = require("boyd")

local mod = boyd.mod { id = "My_Mod", name = "My Mod" }

local rock = mod:item {
    id = "my_mod_pet_rock",
    name = "pet rock",
    description = "A reassuringly heavy rock.",
    symbol = "*",
}
rock:mass_grams(400)
rock:volume_ml(250)
rock:price_cents(10)
rock:material("stone", 1)
rock:on_use(function(context)
    context:message("The rock remains stoic.")
    return 0
end, "Contemplate the rock")
```

That is a complete, discoverable, loadable mod: an item with a use action.

You can scaffold the same structure, with metadata, instead of writing it by
hand:

```sh
python3 tools/create_lua_mod.py /path/My_Mod --template minimal \
    --name "My Mod" --version "1.0.0" --author "you"
```

The scaffolder emits `main.lua`, a root `mod.lua` metadata module, and optional
LuaLS editor files. On Windows without a `python3` shim, use `python` or `py -3`;
pass `--no-metadata` to omit `mod.lua`.

### How loading works

1. The engine scans mod directories for `main.lua` (or `mod.lua`).
2. Optional `mod.lua` returns metadata; `main.lua` runs and stages everything.
3. Content handles created through `mod:<builder>()` are **staged** and then
   **added once** after `main.lua` finishes (the platform flushes them).
4. The content transaction is validated and applied; if anything fails, the whole
   candidate is rolled back and the game reports an error.

You never call `require("boyd")` more than once per file; `boyd` is a
state-owned table (reachable as `package.loaded["boyd"]`, never a global).

---

## 2. Mod discovery and metadata

### Layout

```text
data/mods/My_Mod/            (or <user moddir>/My_Mod/)
├── main.lua                 required entry point
├── mod.lua                  optional metadata
├── content/                 author choice (modules)
├── runtime/                 author choice (modules)
└── lib/                     author choice
```

- A directory containing `main.lua` **or** `mod.lua` is a Platform candidate.
- Any `.lua` file can be loaded with `require`; the platform prepends a
  mod-local searcher that resolves `name.lua` and `name/init.lua` relative to the
  mod root, so `require("content.items")` finds `content/items.lua`.
- The standard `require` searchers are preserved; you can load modules shipped
  beside `main.lua` and, where the OS allows it, native libraries.

### Metadata: `mod.lua`

`mod.lua` is executed during the mod list scan and must return exactly one
`boyd.ModDefinition`:

```lua
-- data/mods/My_Mod/mod.lua
local boyd = require("boyd")

return boyd.ModDefinition {
    id = "My_Mod",                     -- stable id (1..256 bytes, no '#')
    name = "My Mod",                   -- display name (<=512 bytes)
    version = "1.0.0",                 -- <=128 bytes
    dependencies = { "dda" },          -- mod ids that must load first
    authors = { "you" },
    description = "What it does.",
    category = "content",              -- must be a known mod category
    entry = "main.lua",                -- optional, relative to the mod root
    core = false,
}
```

Notes:

- If `mod.lua` is omitted, the mod id defaults to the directory name and
  `main.lua` is the entry.
- The metadata executes trusted code; the game shows a one-time execution-risk
  notice before scanning.
- `id` is independent of the directory name.
- `dependencies` should include `"dda"` if you build on base content.

---

## 3. The `boyd.mod` SDK

`boyd.mod` is a thin sugar layer over the native API. It exists to remove
boilerplate; the raw API is always available underneath (see §13).

```lua
local mod = boyd.mod {
    id = "My_Mod",
    name = "My Mod",
    version = "1.0.0",
    dependencies = { "dda" },
}
```

### `mod:<builder>(options)` — stage content

Creates a definition through the matching `boyd.content` builder, stages it for
end-of-entry commit, and returns the builder handle so you can configure it with
method calls:

```lua
local item = mod:item { id = "x", name = "X", symbol = "*" }
item:mass_grams(100)
item:on_use(function(ctx) end, "Use")
```

The handle is not sealed until the entry finishes, so all method calls before
that point are valid.

### `mod:add(handle)`

Adds a handle immediately. Use it for builders that have no `mod:` shorthand:

```lua
mod:add(boyd.content.edit_item("existing_item"):flag("NONCONDUCTIVE"))
```

### `mod:handler(name, fn, version?)`

Registers a **named** callback without scheduling anything. Required for
callbacks whose identity is persisted (task/recurring/migration handlers), so
that saved data still resolves after a load. Register them from your
`configure()` at load time.

### `mod:hook(hook_name, fn)` and `mod:event(event_name, fn)`

Subscribe to a native hook or a game event with a function directly. See §7/§8.

### `mod:after`, `mod:every`, `mod:recurring`, `mod:migrate_task_payload`

Persisted scheduling helpers; see §6.

### `mod:message(text)` and `mod.state`

Shortcuts for `boyd.services.message` and `boyd.state`.

### `mod.content`

The raw `boyd.content` table, for builders without a shorthand or `edit_*`.

### Available `mod:` shorthands

`item, recipe, requirement, tool_quality, proficiency, proficiency_category,
monster, species, monster_attack, monster_faction, item_group, harvest,
behavior, mutation_category, mutation_type, character_modifier, magic_type,
emission, faction, terrain, furniture, trap, damage_type, ammo_effect,
end_screen, activity_type, weather_type, widget, spell, technique, martial_art,
mission, scenario, profession, addiction_type, field_type, effect_type,
overmap_terrain, overmap_special, vehicle, vehicle_part, zone_type, vitamin,
material, skill, start_location, region_settings, map_extra, construction,
json_flag, body_part, anatomy, weakpoint_set, morale_type, disease_type, wound,
connect_group, npc_class, option_slider, snippet_category, sound_effect,
playlist, score, achievement, help_topic, item_category, recipe_category,
recipe_group, ammunition_type, fault, fault_fix, fault_group,
harvest_drop_type, item_action, monster_flag, monster_group, movement_mode,
mutation, plant_lifecycle, relic_procgen, scent_type, speed_description,
sub_body_part, terrain_transform, weapon_category, city, climbing_aid, dream,
event_statistic, event_transformation, gate, math_function, overlay_order,
post_process_generator, profession_group, speech_pool, trait_group,
vehicle_group`

Any other builder is reachable as `boyd.content.<Name>` (see §4) and staged with
`mod:add`.

---

## 4. Content authoring

All content is created through `boyd.content` builders (or their `mod:`
shorthands). A builder takes a table of options (usually including `id` and
`copy_from`) and returns a handle with chainable methods named after the JSON
fields.

### 4.1 Items

```lua
local charm = mod:item {
    id = "my_mod_charm",
    name = "example charm",
    description = "A tiny proof that content can be authored in Lua.",
    symbol = "*",
}
charm:mass_grams(20)
charm:volume_ml(10)
charm:price_cents(250)
charm:material("steel", 1)
charm:quality("CUT", 2)          -- tool quality (id, level)
charm:flag("DURABLE_MELEE")
charm:on_use(use_handler, "Listen to the charm")
```

- `on_use(fn, label)` binds a use action (a function or a legacy handler id).
- `on_consume(fn)` binds a consumption handler.
- `copy_from = "base_item_id"` inherits an existing item's fields.
- Editing an existing item: `boyd.content.edit_item("id"):flag("…")`.

### 4.2 Recipes, requirements, qualities, proficiencies

```lua
local recipe = mod:recipe {
    id = "my_mod_charm",
    result = "my_mod_charm",
    category = "CC_OTHER",
    subcategory = "CSC_OTHER_OTHER",
    skill = "fabrication",
    difficulty = 1,
    duration_moves = 500,
    autolearn = true,
}
recipe:component_any {
    { id = "scrap", count = 1 },
    { id = "steel_chunk", count = 1 },
}
recipe:tool_any {
    { id = "hammer", count = 1 },
    { id = "rock", count = 1 },
}

local uncraft = mod:recipe {
    id = "my_mod_charm_uncraft",
    result = "my_mod_charm",
    uncraft = true,
    autolearn = true,
}

local req = mod:requirement { id = "my_mod_circuitry", name = "basic circuitry" }
req:component_any { { id = "scrap", count = 2 } }

local quality = mod:tool_quality { id = "my_mod_tuning", name = "Purification Tuning" }
quality:usage(1, "Basic filtering")

mod:proficiency_category { id = "my_mod_prof_cat", name = "My Modding" }
mod:proficiency {
    id = "my_mod_engineering",
    name = "Lua Modding Principles",
    category = "my_mod_prof_cat",
}
```

### 4.3 Monsters, species, attacks, behavior trees, harvest

```lua
local fac = mod:monster_faction { id = "fac_my_drone" }
fac:attitude("friendly", "fac_my_drone")
fac:attitude("neutral", "human")

local species = mod:species { id = "SPECIES_MY_DRONE" }
species:flag("ELECTRONIC")
species:anger("HURT")
species:fear("FIRE")

local attack = mod:monster_attack { id = "atk_my_pulse", cooldown = 4 }
attack:policy(function(payload) return true end)   -- called when it lands

local drops = mod:item_group { id = "ig_my_drops", kind = "collection" }
drops:item("scrap", 50)
drops:item("battery", 30)

local harvest = mod:harvest {
    id = "harvest_my_drone",
    message = "You salvage the components.",
    leftovers = "ruined_chunks",
}
harvest:drop { output = "scrap", category = "flesh", base_minimum = 1, base_maximum = 3 }

local patrol = mod:behavior { id = "my_ai_patrol", goal = "patrol" }
patrol:when(function(payload) return true end, "nearby", false)

local combat = mod:behavior { id = "my_ai_combat", goal = "combat" }
combat:score(function(payload) return 10.0 end, "standard")

local root = mod:behavior { id = "my_ai_root", strategy = "utility" }
root:child("my_ai_combat")
root:child("my_ai_patrol")

local drone = mod:monster {
    id = "mon_my_drone",
    name = "training drone",
    symbol = "d",
    color = "c_cyan",
    default_faction = "fac_my_drone",
    death_drops = "ig_my_drops",
    hp = 40, speed = 100, aggression = 0, morale = 100,
    melee_skill = 2, melee_dice = 1, melee_sides = 4, dodge = 2,
    harvest = "harvest_my_drone",
}
drone:material("steel", 2)
drone:species("SPECIES_MY_DRONE")
drone:flag("SEES")
drone:attack("atk_my_pulse", 4)
drone:goal("my_ai_root")
drone:on_death(function(payload) end)
```

### 4.4 Mutations and character modifiers

```lua
mod:mutation_category {
    id = "MY_CAT",
    name = "My Adept",
    mutagen_message = "Clarity floods your mind.",
    skip_consistency_test = true,
}

local modr = mod:character_modifier {
    id = "my_crafting_efficiency",
    description = "Faster crafting.",
    operation = "multiply",
}
modr:evaluate_with(function(payload) return 1.15 end)
```

### 4.5 Magic and emissions

```lua
local magic = mod:magic_type {
    id = "magic_my_cybermancy",
    energy = "mana",
    energy_color = "c_light_blue",
    cannot_cast_message = "Your flow is disrupted.",
}
magic:progression(level_fn, exp_fn)
magic:casting_experience(cast_exp_fn)
magic:failure_chance(fail_fn)
magic:on_failure(on_failure_fn)

local emission = mod:emission {
    id = "emit_my_mist",
    field = "fd_smoke",
    intensity = 1,
    quantity = 4,
    chance = 50,
}
emission:profile(function(payload)
    return { field = "fd_smoke", intensity = 1, quantity = 3, chance = 40 }
end)
```

### 4.6 Editing and extending existing content

```lua
boyd.content.edit_item("existing_item"):flag("NONCONDUCTIVE")
boyd.content.edit_recipe("existing_recipe"):difficulty(2)
boyd.content.extend_item_group("existing_group"):item("my_mod_scrap", 10)
```

`extend_item_group` appends to an existing group; `edit_*` mutates a definition
the platform already knows about. A mod may only modify definitions it owns or
explicitly extends through these APIs.

### 4.7 Builder catalogue

The full set of builder names is in the appendix. Common top-level builders:

- Items: `Item`, `ItemGroup`, `AmmunitionType`, `AmmoEffect`, `DamageType`,
  `Material`, `Vitamin`, `JsonFlag`, `ItemCategory`, `ItemAction`.
- Crafting: `Recipe`, `Requirement`, `RecipeGroup`, `RecipeCategory`,
  `ToolQuality`, `Proficiency`, `ProficiencyCategory`, `Skill`, `SkillDisplay`,
  `WeaponCategory`, `NestedRecipeCategory`, `ScentType`, `MathFunction`.
- Creatures: `Monster`, `Species`, `MonsterAttack`, `MonsterFaction`,
  `MonsterFlag`, `MonsterGroup`, `Behavior`, `EffectType`, `FieldType`,
  `DiseaseType`, `Wound`, `WoundFix`, `MoraleType`, `BodyPart`, `Anatomy`,
  `BodyGraph`, `SubBodyPart`, `WeakpointSet`, `ConnectGroup`, `Harvest`,
  `HarvestDropType`.
- Character: `Profession`, `ProfessionGroup`, `Scenario`, `Mission`,
  `Bionic`, `Mutation`, `MutationCategory`, `MutationType`, `Enchantment`,
  `CharacterModifier`, `MagicType`, `Spell`, `MartialArt`, `Technique`,
  `AddictionType`, `MovementMode`, `Achievement`, `Conduct`, `Dream`,
  `Widget`, `ProfessionItemBonus`, `ProfessionItemSubstitution`, `TraitGroup`.
- World: `OvermapTerrain`, `OvermapSpecial`, `OvermapConnection`, `City`,
  `Dimension`, `RegionSettings`, `Terrain`, `Furniture`, `Trap`, `MapExtra`,
  `Vehicle`, `VehiclePart`, `VehicleGroup`, `ZoneType`, `StartLocation`,
  `Faction`, `FactionMission`, `NpcClass`, `Npc`, `OptionSlider`, `WeatherType`,
  `WeatherGenerator`, `Horde`/`MonsterGroup`, `EventStatistic`,
  `EventTransformation`.
- Presentation: `EndScreen`, `ActivityType`, `Score`, `SpeechPool`, `HelpTopic`,
  `SnippetCategory`, `Playlist`, `SoundEffect`, `SoundEffectPreload`,
  `OverlayOrder`.

For each builder, method names mirror the JSON field names (for example
`:mass_grams`, `:volume_ml`, `:price_cents`, `:material`, `:flag`, `:quality`,
`:component_any`, `:tool_any`, `:attitude`, `:when`, `:score`, `:policy`,
`:profile`, `:evaluate_with`). When in doubt, `copy_from` an existing definition
and inspect its JSON.

---

## 5. Callbacks and persisted handlers

### Function-first callbacks

Anywhere the API expects a callback you can pass a Lua function. The platform
registers it internally; you never manage ids:

```lua
charm:on_use(function(context) ... end, "Use")
emission:profile(function(payload) ... end)
mod:hook("on_craft_result", function(payload) ... end)
mod:event("world_ready", function(event) ... end)
```

A function receives a **payload** (a table) or, for item use, a **context**
object with `:message(text)` and `.character` (a handle).

### Persisted callbacks need names

Callbacks whose identity is stored in the save (task handlers, character
recurring handlers, task payload migrations) must be registered under an
explicit stable name **while the entry runs**, so they still resolve after a
load:

```lua
-- in your module
function M.configure(mod)
    mod:handler("my_tick", M.tick, 1)          -- register at load
end

function M.use(context)
    mod_ref:after(10, "my_tick", M.tick, payload, { scope = "character" })
end
```

If a saved task references a handler that is not registered at load, the
platform discards the task with a "discarded persistent task" warning. Always
register persisted handlers from `configure()` (called from `main.lua`).

### Legacy string ids (escape hatch)

A string is still accepted wherever a callback is accepted, referring to a
handler registered with `boyd.runtime.handler(id, fn, version)`. This exists for
compatibility and advanced use; prefer functions.

---

## 6. Delayed and recurring tasks

Tasks are persisted and survive save/load, so the handler needs a stable name.
`mod:after` / `mod:every` can derive one from the callback's source location, or
you can pass an explicit name for full control.

```lua
-- one-shot, fires after 10 turns; name derived from the function's location
local id = mod:after(10, handler_fn, { amount = 3 },
    { version = 1, scope = "character", actor = some_handle })

-- equivalent, with an explicit name
local id = mod:after(10, "my_tick", handler_fn, { amount = 3 },
    { version = 1, scope = "character", actor = some_handle })

-- repeating, every 30 turns
local id = mod:every(30, "my_pulse", handler_fn, payload,
    { version = 1, scope = "world" })

-- recurring character effect handler (effect + interval callbacks)
mod:recurring("my_recurring", effect_fn, interval_fn)

-- payload migration when you change a task's payload shape
mod:migrate_task_payload("my_tick", 1, 2, function(old_payload)
    return { amount = old_payload.amount or 0 }
end)
```

Handler payload:

```lua
function handler(task)
    -- task.id, task.due_turn, task.overdue_turns, task.recurring,
    -- task.interval_turns, task.next_due_turn, task.owner, task.owner_mod_id,
    -- task.participants, task.actor, task.actor_kind, task.payload_version,
    -- task.payload
    if task.actor == nil then return end
    -- ...
end
```

Rules and behaviours:

- `scope` is `"world"` (default) or `"character"`.
- `actor` (optional) is a `GameHandle` (character/item/monster/vehicle). It is
  resolved to a stable id and restored on load; if it is unavailable the task is
  retried (every 3600 turns for items/monsters/vehicles) or discarded.
- `payload_version` must match the registered handler version (defaults to the
  handler's version).
- A handler that returns `false` for a recurring task cancels it.
- Query/cancel with `boyd.tasks.get(id)`, `boyd.tasks.next()`,
  `boyd.tasks.list()`, `boyd.tasks.cancel(id)`.
- There is a limit of 1024 tasks per mod.

---

## 7. Events

Subscribe to lifecycle and game events:

```lua
mod:event("world_ready", function(event)
    -- event.new_game (boolean)
end)
mod:event("before_save", function(event) end)
mod:event("after_save", function(event)
    -- event.success, event.error
end)
mod:event("shutdown", function(event) end)
mod:event("game:character_gains_effect", function(event)
    -- event.type, event.turn, event.data, event.data_types, event.actors
end)
```

Payload shape:

- `type`: the native event name (string).
- `turn`: the game turn.
- `data`: event fields (scalars become Lua numbers/strings; ids become strings).
- `data_types`: the native type of each field.
- `actors`: `GameHandle`s for character fields, keyed by field name (for example
  `event.actors.character`), plus `speaker`/`interlocutor` where applicable.

Game events are addressed as `game:<event_type>` (for example
`game:character_gains_effect`, `game:game_load`). Subscribe only to events the
engine emits; unknown names are rejected at load.

---

## 8. Native hooks

Hooks let you observe or intercept engine actions. Subscribe with
`mod:hook(name, fn)`. Intercept hooks can return a result table (for example
`{ allow = false }`).

This example ships a permanent probe (`runtime/hook_probe.lua`) that subscribes
to every observe hook plus the boolean-returning intercept hooks, counts
firings, and returns `true` so interceptable hooks keep native behaviour.
Intercept hooks whose result is not a plain allow/deny boolean are not
subscribed by the probe. It subscribes only when
`LUA_PLATFORM_HOOK_PROBE` is enabled (Options → Debug). Read the counters from
the codex **Live State Inspector**, and toggle per-firing notices from the
**Sandbox → Toggle hook probe verbose mode** entry.

Observe hooks (45):

`on_bionic_activated, on_bionic_deactivated, on_bionic_processed,
on_character_death, on_character_effect, on_character_effect_added,
on_character_effect_removed, on_character_reset_stats, on_control_npc,
on_craft_result, on_creature_blocked, on_creature_dodged,
on_creature_loaded, on_creature_melee_attacked, on_creature_performed_technique,
on_creature_spawn, on_dialogue_end, on_explosion_start, on_game_load,
on_game_save, on_game_started, on_mapgen_postprocess, on_mission_end,
on_mission_start, on_mon_death, on_mon_effect, on_mon_effect_added,
on_mon_effect_removed, on_monster_do_turn, on_monster_examine_menu_entry,
on_monster_loaded, on_monster_spawn, on_monster_tame, on_mortar_fired,
on_mutation_activated, on_mutation_deactivated, on_mutation_processed,
on_npc_do_turn, on_npc_interaction, on_npc_loaded, on_npc_spawn, on_shoot,
on_throw, on_weather_changed, on_weather_updated`

Intercept hooks (15): `on_avatar_fatal, on_character_display_skill_action,
on_character_display_skill_info, on_character_try_move, on_dialogue_option,
on_dialogue_start, on_elevator_try_use, on_make_mapgen_factory_list,
on_monster_get_examine_menu_entries, on_monster_try_move, on_npc_fatal,
on_npc_try_move, on_player_try_move, on_try_monster_interaction,
on_try_npc_interaction`

Example:

```lua
mod:hook("on_creature_melee_attacked", function(payload)
    -- payload.attacker, payload.target, payload.weapon, payload.success
end)
mod:hook("on_craft_result", function(payload)
    -- payload.character, payload.recipe, payload.result, payload.batch
end)
mod:hook("on_character_try_move", function(payload)
    return { allow = true }    -- intercept hooks can veto
end)
```

Notes:

- Optional priority: `mod:hook(name, fn, { priority = N })` (or a bare number as
  the third argument).  Higher priority runs first; equal priorities keep
  registration order.  Cataclysm-BN's descriptor form
  `game.add_hook(name, { priority = N, fn = fn })` is also accepted.
- Hooks run only on the main thread; worker-thread calls are ignored.
- Callback recursion is limited (depth 16); deeper calls are logged and skipped.
- Hook payloads carry generation-checked handles, never raw pointers.

---

## 9. Persistent state

Two durable scopes:

```lua
boyd.state.character.set("k", value)
local v = boyd.state.character.get("k", fallback)
local keys = boyd.state.character.keys(after_key, limit)

boyd.state.world.set("k", value)
```

- Values may be booleans, integers, floats, strings, `null`
  (`boyd.services.types.null`), arrays of those, and coordinates.
- `get(key, fallback)` returns the fallback when absent; use
  `boyd.services.types.null` to store an explicit null distinct from absence.
- Writes are saved to sidecar files:
  - character: `<character save>.lua_platform.json`
  - world: `<world folder>/lua_platform_world.json`
- Limits: 1024 keys, 256-byte keys, 64 KiB strings, 512 KiB total values,
  arrays up to 512 nodes and 8 levels deep; only finite doubles.

Example:

```lua
local uses = boyd.state.character.get("my_uses", 0) + 1
boyd.state.character.set("my_uses", uses)
```

---

## 10. Presentation and interaction

```lua
boyd.presentation.notice("Some text")
boyd.presentation.notice_top("Top of screen")
boyd.presentation.notice_large("Big")
boyd.presentation.notice_any_key("Press a key")
local answer = boyd.presentation.confirm("Proceed?")          -- boolean
local text = boyd.presentation.input_text("Name?")            -- string or nil
local choice = boyd.presentation.choose("Pick one", {
    { id = "a", label = "Option A", description = "does A" },
    { id = "b", label = "Option B", description = "does B" },
})
boyd.presentation.play_sound("path/to/sound.ogg")
```

Interaction helpers (from `boyd.services.interaction`) include
`choose_direction`, `choose_adjacent`, `choose_area`, `choose_map_square`,
`choose_overmap_point`, `confirm`, `input_number`, `input_text`, `look_around`,
and `play`/`play_ambient` for sounds.

Canvas UI (`boyd.presentation.canvas`) provides a bounded ImGui drawing surface
(rectangles, text, sprites, buttons) for advanced in-game UIs.

---

## 11. Services reference

`boyd.services` exposes read-only snapshots and capability-checked operations.
Operations that mutate the game require an active runtime callback (i.e. you are
inside a callback, not at load), and some are blocked inside mapgen callbacks.

### Top-level functions

`message(text)`, `format(fmt, …)`, `translate(text[, context])`,
`translate_plural(singular, plural, count[, context])`, `turn()`,
`expand_for(…)`, and read-only snapshots:

`character_snapshot, inventory_snapshot, equipment_snapshot, item_contents_snapshot,
effects_snapshot, mutations_snapshot, bionics_snapshot, skills_snapshot,
missions_snapshot, activity_snapshot, movement_modes_snapshot, time_snapshot,
weather_snapshot, current_tile_snapshot, nearby_creatures_snapshot`

### Value helpers (`boyd.services.types`, `units`, `time`, `coords`, `enums`, `serde`)

```lua
boyd.services.types.id("item", "rock")        -- typed id
boyd.services.types.null                      -- explicit null value
boyd.services.time.snapshot().turn            -- current turn
boyd.services.time.duration(31, "turn")       -- duration value
boyd.services.time.advance(10)                -- advance the calendar
boyd.services.random.int(1, 6)
boyd.services.random.one_in(4)
boyd.services.coords.point(x, y)
boyd.services.serde.encode(value) / .decode(text)
```

### Commonly used namespaces

The appendix lists the function names implemented for each domain. Highlights:

- `boyd.services.characters` — `snapshot`, `adjust(handle, {stamina=…, pain=…,
  focus=…})`, `set_hp`, `set_hp_group`, `heal(handle, body_part, amount)`,
  `damage`, `modify_attributes`, `attack`, `cast_spell`, `emit`, `explosion`,
  `has_flag`, `has_profession`, `is_alive`, `body_parts`, `nearby`,
  `visible_monsters`, `training_offers`, and more.
- `boyd.services.needs` — `get/set/modify`, `modify_health`, `morale`,
  `add_morale/remove_morale`, `modify_vitamin`, `daily_calories`.
- `boyd.services.effects` — `add(handle, id, duration)`, `remove`, `has`, `get`,
  `list`, `adjust_intensity`, `update`.
- `boyd.services.items` — `give`, `give_group`, `transfer`, `consume`,
  `wield/wear/unequip`, `set_flag/has_flag`, `quality`, `set_var/get_var`,
  `activate`, `transform`, `snapshot`, and more.
- `boyd.services.inventory` — `consume`, `has_items_sum`, `choose`, `page`.
- `boyd.services.time` — `snapshot`, `advance`, `set_now`, `reschedule`,
  `calendar`, `limits`.
- `boyd.services.random` — `int`, `one_in`, `chance`, `random`, `sample_integers`.
- `boyd.services.messages` / `boyd.services.text` — formatting and translation
  helpers.
- `boyd.services.map` / `world` / `overmap` — tile queries, spawning, fields,
  light, line of sight, item spawning, overmap search.
- `boyd.services.npcs` / `npc_services` / `followers` — NPC classes, followers,
  dialogue, services, orders, missions.
- `boyd.services.vehicles` — parts, fuels, spawn/destroy, controls, repair.
- `boyd.services.spells` — spells, mana, leveling, casting.
- `boyd.services.mutations` — grant/remove/replace, activation, purifiability.
- `boyd.services.camps` — camp core, tasks, resources, workers.
- `boyd.services.factions` / `hordes` / `zones` / `weather` / `trade` —
  domain operations.

Read-only snapshots never expose writable engine objects; they are detached
copies. Handles are generation-checked and become invalid after the owning
runtime retires, a world reload, or the object is destroyed.

---

## 12. Dialogue

```lua
boyd.dialogue.register_topic {
    id = "my_topic",
    dynamic_line = function(context) return "Hello, traveler." end,
    responses = {
        { text = "Who are you?", topic = "my_topic_who" },
        { text = "Goodbye.", topic = "TALK_DONE" },
    },
}

boyd.dialogue.extend_topic("TALK_MAIN", {
    responses = { { text = "Ask about my mod", topic = "my_topic" } },
})

-- handler-based topic
mod:handler("my_topic_handler", function(context) return "Hi." end, 1)
boyd.runtime.dialogue_topic("my_topic", "my_topic_handler")
```

`boyd.dialogue.limits` reports the platform's dialogue limits. Dialogue
callbacks receive a context with the speaker/interlocutor handles.

---

## 13. Raw API and the string escape hatch

Everything `boyd.mod` does is available directly:

```lua
local item = boyd.content.Item { id = "x", name = "X", symbol = "*" }
item:mass_grams(100)
boyd.content.add(item)                 -- stages and seals the handle

boyd.content.replace(definition)       -- replace an owned definition
boyd.content.edit(definition)          -- edit an owned definition
boyd.content.extend_item_group(definition)

boyd.runtime.handler("id", fn, 1)      -- register a named callback (legacy)
boyd.runtime.on("world_ready", fn)     -- functions or ids accepted
boyd.runtime.hook("on_craft_result", fn)
boyd.runtime.character_recurring("effect_id", "interval_id")
boyd.runtime.migrate_task_payload("id", 1, 2, fn)

boyd.tasks.after(turns, "handler_id", payload, version, scope, actor)
boyd.tasks.every(interval, "handler_id", payload, version, scope, actor)
boyd.tasks.cancel(id); boyd.tasks.get(id); boyd.tasks.next(); boyd.tasks.list()
```

Because `boyd.content.add` seals a definition, configure the handle fully before
adding it. `boyd.mod`'s `mod:<builder>()` hides this by deferring the add to the
end of the entry.

---

## 14. Debugging

- Enable **Options → Debug → “Log Lua platform hook and handler dispatches”**
  (`LUA_PLATFORM_DEBUG`). Dispatches are aggregated and written to `debug.log`
  **once per turn** as `Lua-first dispatch summary: <category> <name> x<count>
  (<µs>)`, where category is `hook`, `event`, `item_use`, `monster_attack`,
  `task_scheduled`, `task_dispatched`, etc. This avoids per-firing log I/O while
  still showing which hooks fired and how often. Startup still logs
  `Lua-first Platform active Mods: N` and `Lua-first anonymous handler
  registered: <mod>:auto:N`; callback errors (`Lua-first Platform callback … failed`)
  are logged as they happen.
- **Options → Debug → “Enable the example native hook probe”**
  (`LUA_PLATFORM_HOOK_PROBE`) makes the bundled example subscribe to every native
  hook and count firings. It is off by default because the per-turn and per-move
  hooks would otherwise add overhead; enable it only while debugging.
- The bundled example ships a **Lua Modding Codex** item with a Live State
  Inspector (shows persisted character/world values and, when the probe is
  enabled, per-hook firing counts) and Self-Diagnostics (runs API assertions).
- Platform errors during load are reported as
  `Error loading/applying/finalizing Lua-first …`; a rejected metadata file logs
  `Rejected Lua-first Mod at …`.
- Callback errors are logged and shown as in-game red messages; they do not
  crash the game.

---

## 15. Limits and gotchas

- **Handles seal on add.** Configure a builder handle fully, then add it. Use
  `mod:<builder>()` (deferred) to avoid this entirely.
- **Persisted handlers must be registered at load.** Use `mod:handler(name, fn)`
  from `configure()`. Otherwise saved tasks are discarded on load.
- **Function vs name.** Non-persisted callbacks take functions; `mod:after` /
  `mod:every` can derive a stable name, while `mod:recurring` and
  `mod:migrate_task_payload` require explicit names.
- **Main thread only.** Lua is not reentrant. Off the main thread, observe
  hooks are queued and replayed on the next turn, while intercept hooks are
  skipped with a warning. Keep callbacks fast.
- **Recursion depth 16** for callbacks and events.
- **State limits** as listed in §9; values must be finite and JSON-encodable.
- **Snapshots are copies.** Mutating a snapshot does not change the game; use the
  corresponding service operation.
- **`nil` vs null.** Setting a state key to `nil` removes it; use
  `boyd.services.types.null` for an explicit null.
- **Handles expire** across runtime retirement, world reload, or object
  destruction; check `handle:is_valid()` where available.
- **`subtypes`/`copy-from`** for items: copy-from inherits fields; method calls
  override them.
- **Content rollback** applies to static definitions, not to arbitrary filesystem
  or process side effects your code performs.

---

## 16. Cookbook

### 16.1 An item that restores stamina on use

```lua
local boyd = require("boyd")
local mod = boyd.mod { id = "Stamina_Snack", name = "Stamina Snack" }

local snack = mod:item {
    id = "stamina_snack",
    name = "stamina snack",
    description = "Restores a burst of stamina.",
    symbol = "%",
}
snack:mass_grams(50)
snack:on_use(function(context)
    local result = boyd.services.characters.adjust(context.character, { stamina = 500 })
    if not result.ok then
        context:message("Nothing happens.")
        return 0
    end
    context:message("You feel refreshed.")
    return 0
end, "Eat the snack")
```

### 16.2 A repeating world event

```lua
local boyd = require("boyd")
local mod = boyd.mod { id = "Weather_Crier", name = "Weather Crier" }

mod:handler("crier", function(task)
    boyd.services.message("The crier calls out the hour.")
end, 1)

mod:event("world_ready", function(event)
    mod:every(60, "crier", nil, { version = 1, scope = "world" })
end)
```

### 16.3 A monster that drops a custom item and runs a hook

```lua
local boyd = require("boyd")
local mod = boyd.mod { id = "Scrap_Beast", name = "Scrap Beast" }

local drops = mod:item_group { id = "scrap_beast_drops", kind = "collection" }
drops:item("scrap", 100)

local beast = mod:monster {
    id = "mon_scrap_beast",
    name = "scrap beast",
    symbol = "S",
    color = "c_brown",
    hp = 60, speed = 90, melee_dice = 2, melee_sides = 6,
    death_drops = "scrap_beast_drops",
}
beast:material("flesh", 1)

mod:hook("on_mon_death", function(payload)
    boyd.services.message("The scrap beast clatters apart.")
end)
```

### 16.4 A custom dialogue topic

```lua
local boyd = require("boyd")
local mod = boyd.mod { id = "Greeter", name = "Greeter" }

mod:handler("greeter_line", function(context)
    return "Hello! I am a Lua-authored greeting."
end, 1)

boyd.runtime.dialogue_topic("greeter_topic", "greeter_line")

boyd.dialogue.extend_topic("TALK_MAIN", {
    responses = { { text = "Say hello", topic = "greeter_topic" } },
})
```

### 16.5 Persisted counters and tasks

```lua
local boyd = require("boyd")
local mod = boyd.mod { id = "Counter", name = "Counter" }

mod:handler("counter_tick", function(task)
    local n = boyd.state.character.get("counter", 0) + 1
    boyd.state.character.set("counter", n)
    boyd.services.message("Counter: " .. n)
end, 1)

mod:event("world_ready", function(event)
    mod:after(30, "counter_tick", nil, { version = 1, scope = "character" })
end)
```

---

## 17. Appendix: function name index

Names below are the native `boyd.services`/`boyd.content`/`boyd.runtime` function
names implemented by the platform, grouped by domain. They are a reference, not
a substitute for the payload/return shapes described above.

### Top-level `boyd`

`platform_version, ModDefinition, content, runtime, state, tasks, presentation,
services, dialogue` (plus the SDK's `mod`).

### `boyd.content` builders

`Achievement, ActivityType, AddictionType, AmmoEffect, AmmunitionType, Anatomy,
AttackVector, Behavior, Bionic, Blacklist, BodyGraph, BodyPart,
ButcheryRequirement, CharacterModifier, City, ClimbingAid, Conduct, ConnectGroup,
Construction, DamageType, Dimension, DimensionRegionLayout, DiseaseType, Dream,
EffectType, Emission, Enchantment, EndScreen, EventStatistic,
EventTransformation, ExplosionLight, Faction, FactionMission, Fault, FaultFix,
FaultGroup, FieldType, ForestBiomeComponent, ForestBiomeMapgen, Furniture, Gate,
Harvest, HarvestDropType, HelpTopic, Item, ItemAction, ItemCategory, ItemGroup,
JsonFlag, MagicType, MapExtra, MapExtraCollection, MartialArt, Material,
MathFunction, Migration, Mission, Monster, MonsterAdjustment, MonsterAttack,
MonsterFaction, MonsterFlag, MonsterGroup, MoraleType, MovementMode, Mutation,
MutationCategory, MutationType, NestedRecipeCategory, Npc, NpcClass,
OmtPlaceholder, OptionSlider, OverlayOrder, OvermapConnection, OvermapSpecial,
OvermapTerrain, PlantLifecycle, Playlist, PostProcessGenerator, Profession,
ProfessionGroup, ProfessionItemBonus, ProfessionItemSubstitution, Proficiency,
ProficiencyCategory, Recipe, RecipeCategory, RecipeGroup, RegionSettings,
RegionSettingsCity, RegionSettingsForest, RegionSettingsForestMapgen,
RegionSettingsForestTrail, RegionSettingsHighway, RegionSettingsLake,
RegionSettingsMapExtras, RegionSettingsOcean, RegionSettingsRavine,
RegionSettingsRiver, RegionSettingsTerrainFurniture, RegionTerrainFurniture,
RelicProcgen, Requirement, Scenario, ScentType, Score, ShopkeeperBlacklist,
ShopkeeperConsumptionRates, ShopkeeperWhitelist, Skill, SkillDisplay,
SnippetCategory, SoundEffect, SoundEffectPreload, Species, SpeechPool,
SpeedDescription, Spell, StartLocation, SubBodyPart, Technique, Terrain,
TerrainTransform, ToolQuality, TraitGroup, Trap, Vehicle, VehicleColorPalette,
VehicleGroup, VehiclePart, VehiclePlacement, VehicleSpawn, Vitamin,
WeakpointSet, WeaponCategory, WeatherGenerator, WeatherType, Widget, Wound,
WoundFix, ZoneType`
plus `add, replace, edit, extend_item_group, text, plural_text` and the
`edit_*` family for existing definitions.

### `boyd.runtime`

`handler, on, hook, dialogue_topic, character_recurring, migrate_task_payload`

### `boyd.tasks`

`after, every, cancel, get, next, list`

### `boyd.state`

`character.get/set/keys`, `world.get/set/keys`

### `boyd.presentation` / `boyd.dialogue`

`choose, notice, notice_any_key, notice_large, notice_top, confirm, input_text,
canvas, play_sound` / `register_topic, extend_topic, limits`

### Service namespaces

`achievements, activities, addictions, bionics, camps, characters, constants,
coords, creatures, effects, enums, equipment, factions, followers, gameplay,
handles, hordes, interaction, inventory, item_categories, items, lore, map,
mapgen, martial_arts, messages, missions, mods, monsters, morale, mutations,
native_events, needs, npcs, options, overmap, proficiencies, random, recipes,
registry, relocation, requirements, safety, serde, skills, snippets, sound,
spawns, spells, statistics, targeting, text, tileset, time, trade, types, units,
variables, vehicles, vitamins, weather, world, wounds, zones`

### Selected service functions by domain

- characters: `adjust, add_faction_trust, add_wet, armor, attack, avatar,
  body_parts, can_see, can_see_location, cast_spell, choose_body_part,
  choose_technique, count_nearby, coverage, damage, die, emit, explosion,
  has_flag, has_profession, has_species, heal, hp_group, intimidation, is_alive,
  is_safe, knockback, limb_score, modify_attributes, modify_disposition,
  nearby, pick_body_part, random_body_part, ranged_attack,
  recalculate_enchantments, set_attributes, set_demographics, set_disposition,
  set_hp, set_hp_group, set_movement_mode, snapshot, visible_monsters`
- needs: `get, set, modify, add_morale, remove_morale, clear_morale, morale,
  modify_health, set_health, modify_sleep, reset_sleep, modify_vitamin,
  get_vitamin, set_vitamin, daily_calories`
- effects: `add, remove, has, get, list, adjust_intensity, update`
- items: `activate, consume, give, give_group, transfer, wield, wear, unequip,
  has_flag, set_flag, quality, set_var, get_var, transform, snapshot,
  possible_from_group, ammo_sufficient, gun_damage, melee_damage`
- inventory: `consume, has_items_sum, choose, page, snapshot`
- time: `snapshot, advance, set_now, reschedule, calendar, limits`
- random: `int, one_in, chance, random, random_named, sample_integers`
- interaction: `choose, choose_adjacent, choose_area, choose_direction,
  choose_map_square, choose_overmap_point, confirm, input_number, input_text,
  look_around, play, play_ambient`
- map: `tile, tile_has_flag, field_strength, light_level, items_nearby,
  points_nearby, spawn_item, spawn_item_group, remove_item, bounds, dimension,
  find_location, region, vehicles`
- overmap: `search, closest, closest_city, is_city, reveal, snapshot,
  tile_token, matches, random, limits`
- npcs: `list, get, find_unique, followers, follow_temporarily, leave_player,
  set_attitude, set_faction, set_class, open_dialogue, request_talk,
  visible_allies, modify_opinion, add_debt, set_ai_policy, set_goal, and more`
- vehicles: `get, parts, fuels, spawn, destroy, stop, set_part_enabled,
  set_cruise_velocity, open_part_service, quote_full_repair, start_full_repair,
  rename, set_owner, value, prototype_value`
- spells: `learn, forget, knows, list, get, gain_experience, gain_levels,
  set_level, set_experience, mana, modify_mana, queue_cast, school_level,
  definition, definitions`
- mutations: `grant, remove, remove_category, remove_type, replace, has, list,
  mutate, mutate_category, mutate_towards, set_active, invoke_activation,
  is_purifiable, set_purifiable, set_variant`
- missions: `assign, cancel, complete, fail, abandon, reserve, reserve_random,
  select, selected, set_deadline, step_complete, has_active, is_complete,
  definition, definitions`
- factions: `get, list, members, relationship, relationships, set_relationship,
  set_policy, set_known, modify_reputation, modify_resources, modify_food,
  food, for_character`
- zones: `create, remove, rename, list, get, at, contains, set_enabled,
  set_position, type, types`
- weather: `current, forecast, type, types, generator, set_override,
  clear_override, override_light, set_temperature_override, set_wind,
  activate_lightning`
- camps: `create, get, list, add, remove, adjust, assign_worker, recall_worker,
  start, complete, cancel, consume, storage_tiles, set_owner, rename, snapshot`
- trade: `open, get, quote, commit, order_price, pay, selling_offers`
- crafting/recipes: `get, list, knows, learn, forget, for_recipe, by_skill,
  by_flag, has_flag, limits, all`

## 18. Porting from Cataclysm-BN

BOYD installs a compatibility shim in every Lua state that maps Cataclysm-BN's
`catalua` globals onto the `boyd` API, so a BN mod usually runs with few edits.
The shim is default-on and only uses the public API. Prefer the native `boyd`
API in new code; use the shims as a bridge while porting.

### Global shims

| BN global | boyd target | Fidelity |
| --- | --- | --- |
| `gapi.get_avatar` / `get_creature_at` / `get_monster_at` | `boyd.services.characters.avatar` / `boyd.services.creatures.at` | full |
| `gapi.bub_to_abs` / `abs_to_bub` | `boyd.services.world.to_absolute` / `to_bubble` | full |
| `gapi.add_msg` / `get_messages` | `boyd.services.messages.add` / `recent` | full |
| `gapi.rng` | `boyd.services.random.*` (also callable) | full |
| `gapi.current_turn` | `boyd.services.turn()` | full |
| `gapi.create_item` | `boyd.services.world.spawn_item` / `boyd.services.inventory.give` | partial (needs an abs-ms position) |
| `gapi.get_map` | `boyd.services.map` / `boyd.services.world` | **partial** (no `Map` object) |
| `gapi.add_on_every_x_hook` | `boyd.tasks.every` with an auto-named handler | partial (persisted task, not a hook) |
| `gapi.place_player_overmap_at` / `place_player_local_at` | `boyd.services.relocation.travel_to_omt` / `move` | full (needs a token) |
| `gapi.register_action_menu_entry`, `get_lua_log` | — | none |
| `gdebug.log_info` / `log_warn` / `log_error` / `debugmsg` | `boyd.services.log.info` / `warn` / `error` | full |
| `gdebug.reload_lua_code` / `save_game` / `clear_lua_log` / `set_log_capacity` | — | warning stub |
| `coords.*` and `Point<Kind>.new` / `Tripoint<Kind>.new` | `boyd.services.coords.*` | full |
| `game.add_hook(name, fn\|{priority,fn})` | `boyd.runtime.hook` (see priorities above) | full |
| `game.current_mod` / `active_mods` | set per state / `boyd.services.mods.active()` | full |
| `game.mod_storage[mod]` | proxy over `boyd.state.world` (owning Mod only) | partial |
| `game.mod_runtime[mod]` | in-memory per-state table | full |
| `game.iuse_functions` / `bionic_functions` / `mutation_functions` / `*_ai_functions` / `monster_functions` / `mapgen_functions` | — | **not wired**; assignment logs a warning. Use the declarative builders (`boyd.content.Item:on_use`, `boyd.content.Behavior`, …) and hooks instead. |
| `DamageType` / `BodyPart` / `MsgType` / `MonsterAttitude` | `boyd.services.enums.value(kind, name)` | full |

### Module resolution

`require("lib.<name>")` and `require("bn.lib.<name>")` resolve to
`<data>/lua/lib/<name>.lua` (or `<name>/init.lua`), matching BN's shared
library layout. A Mod may shadow a shared name with its own `lib/<name>.lua`.

### Entry stages

`preload.lua` and `finalize.lua` are optional and, when present, run before and
after the entry (`main.lua`) in the same state and content transaction. This
lets a BN mod keep its three-file layout.

### No 1:1 equivalent

BN's JSON-embedded Lua, generic Lua condition registry, Lua AI/activation
callbacks, item-group post-processors, horde behaviours, action-menu registry,
per-mod storage indexers, and global class usertypes (`Map`, `Inventory`,
`UiList`, `RGBColor`, unit classes) have no direct BOYD equivalent. Rework them
onto declarative builders, services, and hooks.

> The authoritative, machine-readable contract is the `data/lua/` tree
> (`types/boyd_platform_v1.d.lua` plus the generated `reference/*.json`).

---

*End of guide.*
