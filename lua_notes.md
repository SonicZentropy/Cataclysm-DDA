Porting CCB Lua-First Platform v1 → Cataclysm-BOYD
1. What gets ported (source: CCB pinned at 323c80e45e, 2026-09-21)
Component
Size / count
Notes
src/lua/**
63 files
Vendored Lua 5.4.8, compiled as C
src/sol/**
5 files
sol2 3.3.0 (eba86625), fork config (SOL_ALL_SAFETIES_ON)
src/lua_platform_*.{h,cpp}
120 files, ~5.9 MB, ~132k lines
60 cpp / 60 h
— core runtime
~20 files
loader, runtime, runtime_internal/lifecycle/hooks/services/dialogue, state, values, registry, services, handle, identity, canvas, snapshots, mapgen_dispatch, disabled, bindings_{coords,enums,serde,values}
— content staging
7 files, ~1.5 MB
content.h + content_{character,creatures,items,presentation,worldgen} + world_content
— domain services
~33 files, ~2.6 MB
items, creatures, NPCs, camps, trade, vehicles, mapgen, overmap, magic, mutations, missions, factions, zones, hordes, weather, needs, skills, etc.
tests/lua_platform_*
61 files, 328 TEST_CASEs
data/lua/
14 files
ccb_platform_v1.d.lua (514 KB, authoritative), 3 generated reference/*.json, templates
data/mods/Lua_First_Example/
15 files
BOYD’s mods/Lua_First_Example is a stale copy (missing runtime/nano_tonic.lua, all files differ)
tools/
lua_api/ 28 files + generate_builtin_mods.py, create_lua_mod.py
generated-file contract checks
JSON/data edits
EFFECT_LUA_ON_ADDED/TICK/REMOVED flags; core mod deps
no new JSON types
Deferred/optional
data/mods/Migrated_Core (1.27 MB generated), migrate_lua_first.py (1.5 MB) + ledger, ai/ metadata, Android
not needed for the example mod
Architecture: one sol::state per mod, require("ccb") single API, transactional content staging into ~200 native registries, 63 native hooks, ccb.state/ccb.tasks persisted to 2 sidecar JSON files, main-thread-only Lua.
2. BOYD integration surface
213 engine files reference the platform (~1,147 call sites), 70 gated by #if CATA_ENABLE_LUA_PLATFORM (137 occurrences).
Deepest: monster.cpp 33, mod_manager.cpp 31, game_io.cpp 30, game.cpp 29, character.cpp 25, npctalk.cpp 23, martialarts.cpp 19, regional_settings.cpp 17, profession.cpp 29, do_turn.cpp 13.
~70 engine headers gain members/friends/registries (Character, mtype, itype, recipe, trap, ma_technique, weakpoint, profession, scenario, computer, mongroup, horde_entity, dialogue.h …).
Save format: 2 new Character fields (+ NPC copy), computer terminal fields, 2 new sidecar files (<char>.lua_platform.json, <world>/lua_platform_world.json).
Only JSON-visible change: 3 effect-lifecycle flags.
Missing in BOYD: builtin-mod manifest (src/builtin_mods.h + tools/generate_builtin_mods.py), MOD_INFORMATION Lua fields, discovery of main.lua/mod.lua.
3. Critical findings — CCB-only dependencies to adapt
All headers used by the platform exist in BOYD except these (verified by resolving all 290 includes):
Missing
Used by
Plan
thread_pool.h
hooks.cpp, mapgen_dispatch.cpp (is_pool_worker_thread())
tiny shim returning false (BOYD has thread_pool on its threading WIP branch 622fee859df), or defer to that branch
hsv_color.h, vehicle_palette.h, vehicle_price.h
runtime.cpp, vehicles.cpp registries
port these small engine files (~20 KB total) or strip those registry/domain hooks
explosion_light.h, mp_gamestate.h
runtime.cpp (26 users in CCB!), world_services.cpp
CCB custom features (tiles FX / multiplayer) — drop includes, adapt call sites
mod_id_compat.h
runtime_services.cpp
CCB’s dda→ccb core-id shim — skip; keep BOYD core id dda
imgui/imgui.h
runtime_dialogue.cpp
change include to BOYD’s imgui.h (same vendored ImGui)
Other required adaptations:
Core mod id: CCB core is ccb, BOYD is dda. Adapt bundled Lua mods (dependencies = { "dda" }), game_io.cpp core-mod forcing, and any "ccb" data refs. Lua namespace stays ccb.
High-conflict files (BOYD fork divergence): mod_manager.cpp (45.6 % similarity — needs discovery rewrite merge), src/CMakeLists.txt (52 %), do_turn.cpp (55 %), main.cpp (58 %), dialogue.h (BOYD’s ImGui portraits), plus BOYD’s tiles/atlas/crafting-reservation work.
Build systems: CMake globs (new files auto-picked), Makefile needs -lua obj suffix, lua sources, builtin manifest, data/lua install; MSVC Cataclysm-common.props (+..\src\lua, define) and libAL vcxproj (..\src\lua\*.c, remove disabled.cpp, l*.cpp glob already catches platform files); Android needs subdirs/defs/builtin manifest.
CMakePresets.json is byte-identical between forks — no edit.
4. Proposed phases (each ends in a build/test gate)
P0 — Pin & ledger (1–2 d): pin CCB commit, write port ledger mapping every CCB file → BOYD action (copy / adapt / edit-engine / drop).
P1 — Build skeleton (2–3 d): src/lua, src/sol, option CATA_ENABLE_LUA_PLATFORM (default ON), configure_lua_platform(), enabled-source swap vs lua_platform_disabled.cpp, thread_pool shim, Makefile/MSVC/Android wiring. Gate: ON and OFF builds green with no platform code yet.
P2 — Platform core wave (1–2 w): copy loader/runtime/state/values/registry/services/handle/identity/canvas/snapshots/dialogue/mapgen_dispatch/bindings/disabled; port the engine header changes they require (registries, friends, members) and lifecycle call sites (main.cpp, game.cpp, game_io.cpp, do_turn.cpp). Gate: compile + prepare_mods/world_ready/shutdown smoke test.
P3 — Content staging wave (1–2 w): content.h + 5 content transactions + world_content + presentation + the ~200 registry accessors and their header friends. Gate: a Lua mod can declare an item/monster/recipe and roll back cleanly.
P4 — Engine integration (1–2 w): mod_manager discovery + builtin manifest + UI notice, savegame fields + sidecars, debug menu reload, Lua console, EFFECT_LUA_ON_* flags. MVP gate: Lua_First_Example loads, content registers, save/load persists, console executes.
P5 — Services + hook call sites (2–4 w, subsystem batches): effects/magic/martial arts/bionics/mutations → items/crafting → NPCs/dialogue/missions/factions → world/mapgen/overmap/weather/vehicles/zones/hordes/trade/camps. Each batch = platform domain + its engine call sites + focused tests.
P6 — Data, tests, tools, CI (1 w): current Lua_First_Example, data/lua, tools/lua_api, contract regeneration for BOYD’s corpus, test suite, lua-contract workflow. Gate: full [lua][platform] run + ON/OFF matrix.
P7 — Optional: Makefile/MSVC/Android parity, Migrated_Core, migration tooling, ai/ metadata.
Rough total: 6–9 weeks for one developer at full fidelity; MVP (P0–P4) in ~3–4 weeks.
5. Top risks
CCB-only engine features embedded in platform sources (explosion light, multiplayer, vehicle coloring) — must be excised without breaking registry contracts.
mod_manager/game_io conflict with BOYD fork customizations.
132k lines of platform code compiling against BOYD’s slightly different engine snapshot — expect a long compile-error tail (the symbol audit showed all core APIs present, mostly line shifts).
ccb_platform_v1.d.lua/reference JSONs are CCB-corpus-specific; regenerating against BOYD will produce large contract diffs.
ImGui API drift between forks (canvas/presentation code).
Huge single translation units (runtime.cpp 565 KB) stress MSVC.
6. Decisions needed before I execute (my recommendation in bold)
Scope: full Platform v1 (content staging + services; required for Lua_First_Example) — yes, phased as above — or a reduced loader/hooks/state-only integration?
CCB-only engine features: port hsv_color/vehicle_palette/vehicle_price, shim thread_pool, drop explosion_light/mp_gamestate/mod_id_compat — recommended — or port all features?
Core mod id: keep dda and adapt Lua mods — recommended — or rename BOYD core to ccb?
Bundle Migrated_Core + migration tooling/ai/ metadata: exclude initially (optional P7)?
Acceptance matrix: CMake ON/OFF + MSVC + Makefile; Android later — and gate on the full [lua][platform] suite vs the [lua][platform][semantic] subset?
Pin CCB at 323c80e45e (no upstream sync during port)?
Tools/CI: port tools/lua_api contract checks in P6 — recommended — or skip CI for now?
Answer 1–7 and I’ll write the port ledger (P0) and start P1.
