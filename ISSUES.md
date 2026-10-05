# Issues

## How to create new issues properly

Mash button, type words

---

## Contents

- Judgment Day fix log (newest first)
- Judgment Day walkthrough (player guide in `data/mods/judgement_day/README.md`)
- UI changes
- Judgment Day plan (decisions, milestones, story spine, platform changes)
- Status log

---

# Feature (2026-10-01, seventh): two routes per quest item

Every faction item now has a boss route (preferred) and an NPC+craft route:

- Boss route: killing the named boss grants the item directly via the
  `game:character_kills_monster` handler (`sources.on_kill`). No NPC needed.
- Craft route: buy a component from the faction NPC (`sources.buy_component`,
  currency-based) and craft the item. Recipes (`content/recipes.lua`) are
  deliberately slow (2.5M-3.5M moves) and require high levels of two skills.
- New Lua-authored MoM NPC (`content/npcs.lua`): class `NC_JD_PHAVIAN_TECH`,
  template `jd_phavian_tech`, placed in the biokinesis microlab via mapgen
  `queue_npc`; sells `jd_resonance_coupler` for `FMCNote`. This proves Lua NPC
  creation and spawning.
- MoM guard boss `mon_transcendant_alpha_psion` is mapgen-spawned via
  `place_monster`; its death grants the LIXA map.
- Removed the locked-stash item placements. The Xedra relic is given by the
  leader and craftable, so the boss route is NPC-independent.
- Tidal anchor is now craftable (mechanics 9 / fabrication 8).

# Feature (2026-10-01, sixth): mod-sourced quest items

When one of `xedra_evolved`, `mindovermatter`, `magiclysm`, or `Arcana` is
loaded, the matching quest item is no longer granted by the faction claim. It is
placed in that Mod's content (locked location) and/or traded by that Mod's quest
NPC, and the claim requires and consumes it.

- `runtime/integration.lua`: detects all four Mods.
- `runtime/sources.lua` (new): per-anchor source descriptors, item-group
  placement via `services.mapgen.on_postprocess`, `game:character_kills_monster`
  kill tracking, claim resolver, and repeatable NPC-task turn-ins.
- Placement: Xedra -> `field_office_5` evidence rack; MoM ->
  `mom_texopapalotl_crew_shed`; Magiclysm -> `forge_x1y1z0` vault floor; Arcana ->
  `arcana_hermitage_2` safe. Items placed into container furniture via
  `place_item_group`, otherwise on the floor via `place_item`.
- NPC paths: vampire-hunter leader (Xedra, hands over the reusable
  `jd_anointed_reliquary`; using it in a `mortuary` at night summons
  `mon_vampire_anathema` via `services.spawns.monster_configured` at the native
  30..40 radius, sets `Anathema_Ready`/`Anathema_Warnings`, and shows the native
  RUN interrupt inside the item callback; the monster's own special attacks run
  the scripted battle. A cathedral would not work - `cathedral_b_*` is on the
  native withdrawal EOC's holy-ground list, which despawns the Anathema, so the
  rite uses a mortuary and requires night. The leader also offers directions:
  `services.overmap.closest` finds the nearest `mortuary`, `services.overmap.reveal`
  uncovers it, and `services.overmap.edit` drops a danger note ("Mortuary -
  Anathema rite") plus a distance/direction message); Forge Lord
  (Magiclysm, kill a black dragon); the Hermit (Arcana, kill `mon_archon` and
  bring `essence_blood`). MoM is location-only and its map is guarded by
  `mon_transcendant_alpha_psion` ("mathematician A57"), spawned via mapgen
  `place_monster` alongside the item.
- `runtime/{hub,exodii,balthazar}.lua` gate their claims on `sources.claim`.
- Dialogue extensions for the Mod NPC topics are inert when the Mod is absent.
- Docs: README "Mod-sourced items" section.

# Fix (2026-10-01, fifth)

- Entering the breach produced `invalid overmap connection id ""`. The Lua
  breach region omitted the non-optional native `connections` (and other
  non-optional references), so `obj()` ran on an empty id during generation.
  `content/dimension.lua` now sets `forest_composition = "no_forests"`,
  `map_extras = "no_map_extras"`, `terrain_furniture = "default"`,
  `weather = "default"`, and a `connections` block mirroring the default region,
  alongside `cities = "no_cities"`. Mod-only; no rebuild.

# Fix (2026-10-01, fourth)

- "Reload Lua Mod scripts" failed with "add would overwrite existing ...".
  `reload_active_mods` re-ran `validate_runtime(..., check_engine_state=true)`
  after the static-content fingerprint check, but the previous generation's
  definitions are still applied, so every `add` was reported as a conflict.
  The reload candidate is now validated structurally only
  (`check_engine_state=false`); the fingerprint equality already proves the
  static content is identical to the engine-validated active generation.
  Build-required. (A full game restart is unaffected and loads fresh.)

# Fix (2026-10-01, third)

- Mutable special (anthill) "unresolved joins ... existing terrain was open_air"
  at z=-1. Root cause: `generic_factory::finalize()` calls `finalize()` on every
  entry. When a Mod registers a Lua `RegionSettings`, the Platform calls
  `region_settings_registry().finalize()`, which re-ran `region_settings::finalize()`
  on the already-loaded native regions and re-reversed their `default_oter`
  (z-levels mirrored), so the DEFAULT world's z=-1 became `open_air`.
  - Fix: `region_settings::finalize()` is now idempotent (`default_oter_normalized`
    flag), so re-finalizing native regions is a no-op. `load()` resets the flag.
    Build-required.
  - Reverted the earlier (incorrect) pre-reverse in the Lua builder's `apply()`;
    the factory finalize performs the single reversal.
  - `content/dimension.lua` also hardened: sky `open_air` above, breach ground at
    z0, `empty_rock`/`deep_rock` below, plus a feature-flag whitelist so no
    vanilla special can place in the breach. Mod-only.

# Fix (2026-10-01, second)

- `judgement_day` failed with "region settings 'jd_breach_region' references
  unknown default overmap terrain 'open_air'". The Platform's `default_oter`
  validation used the concrete `oter_str_id`, which is not resolvable at the
  mod-validation phase (native OMTs only exist at the type level there). The
  check now also accepts `oter_type_str_id`, consistent with the rest of the
  platform; concrete ids are still resolved in `apply()`.
- `content/dimension.lua`: dropped the optional `forest_composition`/`weather`
  references to reduce native-reference surface. Build-required (native change).

# Fix (2026-10-01)

- `judgement_day` failed to load: `mod:every` was called during the mod entry,
  but persistent tasks only exist after `world_ready`. `runtime/rift_clock.lua`
  now registers the `jd_rift_tick` handler at load and schedules the recurring
  task in a `world_ready` handler, guarded by `boyd.tasks.next` so a restored
  task is not duplicated on load.

# Judgment Day walkthrough

Flavour, play path, debug fast path, ending matrix, and an acceptance checklist
live in `data/mods/judgement_day/README.md`.

# UI changes (2026-10-01)

- Debug menu now has a top-level **Lua…** category (`D_LUA`): open Lua console,
  reload Lua Mod scripts, list active Lua Mods, toggle Lua dispatch logging,
  toggle the example native hook probe. The new actions are also registered in
  the searchable debug-action list under category "Lua"; `RELOAD_LUA_SCRIPTS`
  moved there from "Game".
- The in-game **MAIN MENU** (Escape) now offers **Quit without saving** directly
  below **Save and quit**. The debug-menu Game entry is unchanged.

# Judgment Day — ending questline (active)

Opt-in Lua-first Platform mod `judgement_day` that gives Cataclysm-BOYD an actual
ending questline connecting **Hub 01 / Melchior**, the **Exodii**, and
**Balthazar**, with soft optional integration for **MindOverMatter** and
**Xedra_Evolved**. Chosen shape: a shared endgame spine ("The Five Anchors") with
four endings; Balthazar first, the other three locked initially.

## Locked decisions

- Mod id/name: `judgement_day` / "Judgment Day"; directory
  `data/mods/judgement_day/`.
- Dependencies: `["dda"]` only. MoM/Xedra are **soft** (runtime
  `services.gameplay.mods.is_loaded`); only a psionic dialogue variant depends on
  MindOverMatter today.
- Endings: one of each delivery style.
  - **The Iron Crown** (Balthazar) — non-lethal conversion, play continues; custom
    end screen on eventual death.
  - **Melchior's Horizon** — lethal, `characters.die` -> native end screen.
  - **The Exodus** (Exodii) — run ends without death via new `end_run` service.
  - **The Quiet Coast** — canvas epilogue, world scarred, play continues.
- Ocean anchor uses `ocean_surface`; no world search/reveal (we know it is east).
  Player must **build their own boat**; offshore deploy required.
- Finale is a **new Lua dimension** (not the portal-storm dimension).
- `EndScreen.picture` deferred; do not block on it.
- Epilogues are written onto existing factions (`robofac`, `exodii`,
  `balthazar_fac`) through the native runtime service
  `services.factions.add_epilogue` (the content transaction only edits
  Mod-owned definitions, so `content.edit_faction` was not viable).
- New non-death ending service approved and implemented as
  `services.gameplay.end_run`.

## Milestones

0. **Platform** — added `relocation.travel_to_dimension/clear_dimension`,
   `services.gameplay.end_run`, and `services.factions.add_epilogue`; added the
   `FactionDefinitionOptions.epilogues` field and the `BoydEndRun*` /
   `BoydFactionEpilogue*` option classes; regenerated reference JSONs; contract
   suite + LuaLS clean.
1. **Spine + Iron Crown** — state machine, Rift Index clock, anchor framework,
   Act I contact, Balthazar anchor + spy-thriller, Lua breach dimension,
   Balthazar ending only; other three visibly locked. Playable start->finish,
   save/load safe.
2. **Lore layer (not implemented)** — MoM/Xedra soft hooks (matrix crystals,
   NOBLE HORIZON visions, XEDRA remnant faction, portal-storm "future you"
   beat). Only the psionic dialogue variant ships today.
3. **Act III–IV** — ocean anchor + boat/offshore deploy; full breach dimension;
   finale choice hub.
4. **Other endings** — Melchior, Exodus, Quiet Coast; epilogues onto existing
   factions.
5. **Polish** — balance, achievements, messages, full in-game acceptance.

## Story spine

Melchior is XEDRA-03, Hub 01's prescient AI built on Netherum microportal math
(base-game lab notes + MoM Project PHAVIAN / NOBLE HORIZON). NOBLE HORIZON's doom
precognition ("a giant hand crushing the Earth") is a real signal of the Enemy's
terminal breach. The Exodii's Great Grey has seen this across deadlands.
Balthazar quietly reverse-engineered the pattern to harvest it. The portal storms
are the breach's edge. The player becomes the unpredictable variable.

Five Anchors: (1) Hub 01 HEW storm data, (2) LIXA resonance map, (3) Exodii
resonator, (4) Balthazar power grid, (5) new tidal anchor deployed offshore on
`ocean_surface` from a player-built boat. A world-scoped **Rift Index** (0–100)
escalates weather/hordes/messages across acts.

## Native platform changes made

Declarations (`data/lua/types/boyd_platform_v1.d.lua`):
- `relocation.travel_to_dimension` / `clear_dimension` (native-existing).
- `services.gameplay.end_run`; `services.factions.add_epilogue`.
- `FactionDefinitionOptions.epilogues` plus the `BoydEndRun*` and
  `BoydFactionEpilogue*` option classes.

New behaviour:
- `services.gameplay.end_run(options)` — non-lethal ending display; optionally
  forces an end-screen id, shows native scores/epilogues, and can retire the run
  without killing the avatar (`options.end_run`). Backed by a `forced_id` path in
  `end_screen_data::draw_end_screen_ui` and the public
  `game::show_game_over_sequence()`.
- `services.factions.add_epilogue(id, options)` — appends a power-gated epilogue
  snippet to a runtime faction; idempotent by snippet id. Runtime `epilogue_data`
  is not serialized, so the Mod re-applies it on each load.

Integration fixes (details in the fix log below): region-settings validation now
accepts staged/type-level overmap-terrain ids; `region_settings::finalize()` is
idempotent so it cannot disturb native regions; and the Lua Mod script reload
gate no longer re-runs engine-state validation against still-applied content.

Still future/optional: broader `boyd_platform_v1` declaration work (overmap
search, spawns, full bionics, etc.), breach monsters, and the milestone-2 lore
hooks.

## Risks / gotchas

- `"ocean"` is not a valid OMT id; use `ocean_surface` / `ocean_shore`.
- Cross-dimension mission targets are unsupported by design; drive the finale
  with Lua state, not native mission targets.
- Unloaded dimensions cannot be queried/mutated; build at travel time.
- ScriptMapgenContext cannot place vehicles (boat is player-built).
- Faction epilogue selection is power-band + dynamic-relation based; map endings
  accordingly.

## Validation

`python3 -m unittest discover -s tools/lua_api -p 'test_*.py'` ·
`python3 tools/test_create_lua_mod.py` · `tools/lua_api/mod_sdk.py check` ·
`--check-mods` · in-game acceptance: Balthazar chain, non-lethal conversion,
mid-quest save/load, runtime reload, and graceful load with MoM/Xedra disabled.

## Status log

- 2026-10-01: plan captured.
- 2026-10-01: milestone 0/1 first slice.
  - Scaffolded `data/mods/judgement_day/` (mod.lua, main.lua, content/, runtime/).
  - Implemented state, anchor framework, Rift Index clock, soft MoM/Xedra
    detection, Balthazar alignment dialogue + Iron Crown conversion, and an
    Iron Crown end screen.
  - Declared native-existing `relocation.travel_to_dimension` /
    `relocation.clear_dimension` in the contract; regenerated the three
    reference JSONs.
  - Validation: `lua54` parse OK (10 files); LuaLS clean for mod-owned files;
    contract suite green (91 tests, 11 skipped).
  - Not yet done: Lua breach dimension content; ocean anchor; other three
    endings.
- 2026-10-01: native P1 services implemented (source + declarations).
  - `src/end_screen.{h,cpp}`: `draw_end_screen_ui` accepts a forced end-screen id.
  - `src/lua_platform_runtime_services.cpp`: `services.gameplay.end_run(options)`.
  - `src/lua_platform_factions.cpp`: `services.factions.add_epilogue(id, options)`.
  - `.d.lua`: declared both, plus `FactionDefinitionOptions.epilogues` and the
    `BoydEndRun*` / `BoydFactionEpilogue*` option classes; regenerated references.
  - Validation: contract suite green (91 tests, 11 skipped). **Not compiled or
    run** — the native additions are build-required before they can be used.
  - Build fix: `game::death_screen()` is private, so added public
    `game::show_game_over_sequence()` and used it from `end_run`.
- 2026-10-01: milestone 3 slice (ocean + breach plumbing).
  - `runtime/ocean.lua`: item-driven tidal-anchor deployment on salt-water map
    terrain (`t_swater_dp`/`t_swater_sh`/`t_saltwater_cube`); requires a boat in
    practice.
  - `content/items.lua`: `jd_tidal_anchor` now has a use action.
  - `content/dimension.lua`: authors a real new Platform dimension
    (`judgement_day_breach`) + uniform layout. It currently reuses the native
    `default` region; dedicated breach terrain/mapgen is a follow-up because the
    Lua RegionSettings builder has no `copy-from` and requires a bespoke region.
  - `runtime/breach.lua`: gated `travel_to_dimension` entry into the breach.
  - `runtime/dialogue.lua` + `runtime/balthazar.lua`: the Balthazar power-grid
    anchor is now claimable through dialogue.
  - Validation: `lua54` parse OK (13 files); LuaLS clean for mod-owned files.
- 2026-10-01: all four endings + faction epilogues.
  - `content/epilogues.lua`: snippet-category codas for Iron Crown / Horizon /
    Exodus / Quiet Coast.
  - `content/end_screens.lua`: four condition-gated end screens.
  - `runtime/endings.lua`: finale hub (`presentation.choose`), ending
    resolvers, and per-load epilogue restore.
    - Iron Crown: non-lethal (Balthazar conversion), play continues.
    - Horizon: lethal (`characters.die`) -> end screen + epilogues.
    - Exodus: `gameplay.end_run { end_run = true }` -> screen + epilogues + retire.
    - Quiet Coast: `presentation.canvas` epilogue, play continues.
  - `content/items.lua`: `jd_anchor_controller` walks the player into the breach
    and then presents the finale.
  - Validation: `lua54` parse OK (15 files); LuaLS clean for mod-owned files.
- 2026-10-01: Act II claim paths for the remaining anchors.
  - `runtime/hub.lua`: Hub 01 intercom hands over the HEW weather core and the
    LIXA resonance map (also grants the matching quest items).
  - `runtime/exodii.lua`: Rubik lends the Exodii resonator.
  - `runtime/dialogue.lua`: extends `TALK_ROBOFAC_INTERCOM`,
    `TALK_EXODII_MERCHANT`, and `TALK_EXODII_MERCHANT_Talk`; adds the Hub/Exodii
    claim topics.
  - `runtime/anchors.lua`: grants `jd_anchor_controller` on the first anchor.
  - `runtime/balthazar.lua`: claiming the power grid now also grants the
    `jd_power_governor` item, matching the Hub/Exodii/ocean claims.
  - The five-anchor -> breach -> ending loop is now completable in principle:
    Balthazar governor (dialogue) -> Hub core + LIXA (intercom) -> Exodii
    resonator (Rubik) -> tidal anchor (item, at sea) -> controller -> breach ->
    finale.
  - Validation: `lua54` parse OK (17 files); LuaLS clean for mod-owned files.
- 2026-10-01: breach polish (dedicated terrain + arena).
  - `content/dimension.lua`: custom overmap terrain `jd_breach_ground`, a bespoke
    region settings (`jd_breach_region`, no cities/forests/specials, void-like
    default_oter), the dimension/layout, and a scripted nether-glass arena
    registered through `services.mapgen.on_generate` in world_ready.
  - Platform fix: a Mod's region settings may now reference overmap terrain the
    same Mod defines. `worldgen_validation_index` carries
    `overmap_terrain_ids`, populated from
    `world_content_transaction::staged_overmap_terrain_ids()`, and the
    `default_oter` check accepts staged ids. This is build-required.
  - Validation: contract suite green; `lua54` parse OK (17 files); LuaLS clean.
