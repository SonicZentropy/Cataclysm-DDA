# Lua-First Bundled Example & Mod Developer Tutorial

This bundled Mod is both an executable acceptance fixture and a comprehensive
developer tutorial for the **boyd Lua Platform v1**. It contains 100% pure Lua code:
no JSON definitions, no EOC scripts, no legacy manifests, and no required `lua/`
folder hierarchy.

---

## Directory Structure

```text
data/mods/Lua_First_Example/
├── mod.lua                         -- Mod metadata definition
├── main.lua                        -- Main entry point & wiring
├── README.md                       -- Developer guide & documentation
├── content/                        -- Pure Lua content registrations
│   ├── cleanwater_charm.lua        -- Charm item & recipe fixture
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
- Binds named Lua callbacks via `:on_use(handler_id, label)`.

### 3. Recipes, Uncrafting & Requirements
- Staged via `boyd.content.Recipe { id, result, skill, difficulty, duration_moves, autolearn }`.
- Defines component choices (`:component_any`), tool requirements (`:tool_any`), and reusable requirement definitions (`boyd.content.Requirement`).
- Supports reversible disassembly with `uncraft = true`.
- Custom tool qualities (`boyd.content.ToolQuality`) and proficiencies (`boyd.content.Proficiency`).

### 4. Monsters & Behavior Trees
- Staged via `boyd.content.Monster { id, name, symbol, color, hp, speed, default_faction, harvest }`.
- Custom species (`boyd.content.Species`) with fear/anger triggers.
- Custom monster attacks (`boyd.content.MonsterAttack`) bound to named Lua policies.
- Full utility-based AI Behavior Trees (`boyd.content.Behavior`) with conditional execution (`:when`) and dynamic utility scoring (`:score`).

### 5. Mutations, Traits & Modifiers
- Staged via `boyd.content.MutationCategory` and `boyd.content.MutationType`.
- Dynamic character modifiers (`boyd.content.CharacterModifier`) using named Lua evaluators (`:evaluate_with`).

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
- **Delayed & Periodic Tasks**: Scheduled via `boyd.tasks.after(turns, handler_id, payload, version, owner)`. Survives save/reload cycles.
- **Synchronous Hooks**: Subscribed via `boyd.runtime.hook(hook_name, handler_id)` for combat, crafting, and creature events.

### Nano-tonic gameplay loop

Activate `lua_first_nano_tonic` while carrying a `lua_first_cleanwater_cell`.
One cell is consumed; a visible recovery effect starts three stamina pulses
(+100 each, ten seconds apart). The injector has a sixty-second cooldown.
The native effect event schedules the first pulse. Character state and tasks
persist across saving and loading; loading does not schedule a second chain.
The implementation is in `runtime/nano_tonic.lua`.
