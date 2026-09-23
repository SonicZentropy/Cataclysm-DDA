# Lua-First Bundled Example & Mod Developer Tutorial

This bundled Mod is both an executable acceptance fixture and a comprehensive
developer tutorial for the **boyd Lua Platform v1**. It contains 100% pure Lua code:
no JSON definitions, no EOC scripts, no legacy manifests, and no required `lua/`
folder hierarchy.

> **Full developer guide:** [LUA_MODDING_GUIDE.md](LUA_MODDING_GUIDE.md) — an
> extensive reference for content authoring, callbacks, tasks, events, hooks,
> state, services, dialogue, debugging and limits, with worked examples.

---

## Directory Structure

```text
data/mods/Lua_Example_Mod/
├── mod.lua                         -- Mod metadata definition
├── main.lua                        -- Main entry point & wiring
├── README.md                       -- This file
├── LUA_MODDING_GUIDE.md            -- Full developer guide
├── content/                        -- Pure Lua content registrations
│   ├── example_charm.lua        -- Charm item & recipe fixture
│   ├── items_and_tools.lua         -- Developer codex, multitool & tonic
│   ├── recipes_and_crafting.lua    -- Recipes, uncrafting & proficiencies
│   ├── monsters_and_ai.lua         -- Monster, species, attacks & behavior trees
│   ├── mutations_and_traits.lua    -- Categories, traits & modifiers
│   ├── magic_and_spells.lua        -- Magic types, progression & failures
│   └── environment_and_emissions.lua -- Field emissions & profiles
└── runtime/                        -- Runtime behaviour, UI & hooks
    ├── behaviour.lua               -- Handler bridge & event routing
    ├── tutorial_ui.lua             -- In-game interactive codex UI & sandbox
    ├── tasks_and_state.lua         -- Delayed tasks, policies & diagnostics
    ├── nano_tonic.lua              -- Tonic effect, tasks & state
    └── combat_and_hooks.lua        -- Native game hooks & telemetry
```

---

## Core Features Demonstrated

### 1. Zero-Configuration & `mod.lua`
- A minimal mod only needs `main.lua` at the root.
- Optional `mod.lua` returns a native `boyd.ModDefinition`:
  ```lua
  local boyd = require("boyd")
  return boyd.ModDefinition {
      id = "my_mod",
      name = "My Mod",
      version = "1.0.0",
      dependencies = { "dda" },
  }
  ```

### 2. Items, Tools & Consumables
- Staged via `boyd.content.Item { id, name, description, symbol }`.
- Configures mass, volume, price, materials, qualities (`CUT`, `PRY`, etc.), and durability flags (`DURABLE_MELEE`).
- Binds Lua callbacks directly via `:on_use(fn, label)`.

### 3. Recipes, Uncrafting & Requirements
- Staged via `boyd.content.Recipe { id, result, skill, difficulty, duration_moves, autolearn }`.
- Defines component choices (`:component_any`), tool requirements (`:tool_any`), and reusable requirement definitions (`boyd.content.Requirement`).
- Supports reversible disassembly with `uncraft = true`.
- Custom tool qualities (`boyd.content.ToolQuality`) and proficiencies (`boyd.content.Proficiency`).

### 4. Monsters & Behavior Trees
- Staged via `boyd.content.Monster { id, name, symbol, color, hp, speed, default_faction, harvest }`.
- Custom species (`boyd.content.Species`) with fear/anger triggers.
- Custom monster attacks (`boyd.content.MonsterAttack`) bound to Lua policy functions.
- Full utility-based AI Behavior Trees (`boyd.content.Behavior`) with conditional execution (`:when`) and dynamic utility scoring (`:score`).

### 5. Mutations, Traits & Modifiers
- Staged via `boyd.content.MutationCategory` and `boyd.content.MutationType`.
- Dynamic character modifiers (`boyd.content.CharacterModifier`) using Lua evaluator functions (`:evaluate_with`).

### 6. Magic & Spells
- Staged via `boyd.content.MagicType { id, energy, ... }`.
- Policies for leveling curves (`:progression`), casting exp (`:casting_experience`), failure chance (`:failure_chance`), and failure backlash (`:on_failure`).

### 7. Emissions & Dynamic World
- Staged via `boyd.content.Emission { id, field, intensity, quantity, chance }`.
- Supports dynamic Lua profile calculation per emission event (`:profile`).

### 8. Interactive In-Game Codex UI
- Activate the **Lua Modding Codex (`lua_first_dev_codex`)** in-game to open a native menu powered by `boyd.presentation.choose` and `notice`.
- **Tutorial Chapters**: Read structured guides on all Lua subsystems directly in-game.
- **Sandbox Toolbox**: Test item usage, trigger delayed tasks, and modify persistent variables.
- **Live State Inspector**: Inspect `boyd.state.character` and `boyd.state.world` savefile values in real time.
- **Self-Diagnostics**: Run integrated unit tests and assertion checks.

### 9. State Persistence, Tasks & Hooks
- **Character & World State**: Durable storage via `boyd.state.character.get/set` and `boyd.state.world.get/set`, automatically saved into player/world sidecars.
- **Delayed & Periodic Tasks**: Scheduled via `mod:after(turns, name, fn, payload, options)` / `mod:every(...)`, or the name-free `mod:after(turns, fn, payload, options)` which derives a stable handler name from the function's source location. Survives save/reload cycles.
- **Synchronous Hooks**: Subscribed via `mod:hook(hook_name, fn)` for combat, crafting, and creature events.
- **Permanent Hook Probe**: `runtime/hook_probe.lua` subscribes to the observe hooks and the boolean-returning intercept hooks, but only when **Options → Debug → "Enable the example native hook probe"** (`LUA_PLATFORM_HOOK_PROBE`) is on. Open the codex **Live State Inspector** to see per-hook firing counts, or toggle verbose mode in the **Sandbox** to emit a notice for each firing.
- **Hook priorities**: `mod:hook(name, fn, { priority = N })`; higher priority runs first.
- **Cataclysm-BN compatibility**: the `game` / `gapi` / `gdebug` / `coords` globals, `lib.*` shared modules, and `preload.lua` / `finalize.lua` stages are installed by default to ease porting BN mods (see the guide's "Porting from Cataclysm-BN").

### Nano-tonic gameplay loop

Activate `lua_first_nano_tonic` while carrying a `lua_first_example_cell`.
One cell is consumed; a visible recovery effect starts three stamina pulses
(ten seconds apart, restoring stamina and easing pain). The injector has a
sixty-second cooldown. The use handler schedules the first pulse directly, and
the effect-gained event is demonstrated separately as a counter. Character state
and tasks persist across saving and loading; loading resumes the remaining
pulses. The implementation is in `runtime/nano_tonic.lua`.
