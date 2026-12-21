# Upstream sync log

Newest first. One section per sync; the procedure lives in `.agents/skills/cataclysm-sync/`
and the commands in `.justfile` (`just sync-*`).

## 2026-12-20 — upstream `56ab98f61d` (290 commits)

Branch `sync/upstream-2026-12-20` · 0 reverted · build: **ok** (0 errors, 0 warnings)

### Reverted

(none this sync — the user's revert list was empty)

### Not reverted

(none named this sync)

### Merge decisions

- 18 upstream deletions accepted (Android `app` files, TEST_DATA mod, TropiCataclysm) as already
  removed on the fork; 26 content conflicts resolved.
- `data/json/*`: kept fork values with upstream's new structures/entries — `bionics.json`,
  `cybernetic_traits.json`, `limbs_bionic.json` take upstream's exodii armor move to bodypart
  `armor`, with the fork's acid protection (`"acid": 30`, one `25`) ported onto all 33 new
  armor blocks; `recipes/armor/feet.json` and `custom_boots.json` take the fork side (keeps
  `boots_survivor_hoof` removed and the fork proficiency lists); `monsterdrops/nether.json`
  takes upstream plus fork's `nether_huntsman_drops` copper count `[0,80]`; `materials.json`
  takes upstream plus fork's removed `tainted_bone`, `fur` cut resist 1.25, `faux_fur` bullet 2;
  `mapgen/sewage_treatment.json` upstream plus fork `chem_sulphuric_acid` `count: [2,50]` in a
  55gal drum; `NC_JUNK_SHOPKEEP.json` fork's trimmed misc list plus upstream `tac_fullhelmet_group`;
  `flags.json` fork block plus upstream `BONE_WOUND`; `mapgen/library.json` upstream scalar
  `om_terrain` plus fork weights; `lab_roof.json` keeps fork's merged full_basic/full_mutagen
  roof and neighbor additions; `specials.json` fork entries plus upstream wilderness spawns on
  `Cave`, `Rat Cave`, `outcrop`; `itemgroups/military.json` and
  `aftershock_exoplanet/terrain_groundxeno.json` take upstream.
- `src/map.cpp`: upstream split into `map_ter_furn.cpp`, `map_items.cpp`, `map_contextual.cpp`,
  `map_vehicle.cpp` → took upstream's file split and ported the fork changes: air-setup debug
  messages commented out in `map_ter_furn.cpp`; `SHOW_ALL_ITEMS` gate around `could_see_items`
  and per-category `SPAWN_RATE_` option lookup in `map_items.cpp`; fork's cached
  `map::get_moving_vehicle_targets` (+ `AI_PROF_SCOPE` counters) in `map_vehicle.cpp`.
- `src/game.cpp`: upstream's faction-anger wrappers around examine/use_computer kept, with the
  fork's Lua computer-access handler preserved inside them; `src/iexamine.cpp` keeps the fork's
  suppressed lockpick confirmation while calling upstream's anger check.
- `src/bodypart.h`: restored `legacy_id = "BP_NULL"` (upstream removed the field; the fork's Lua
  platform registry still exposes it and the old loader always reset it to that value).
- `src/wound.{h,cpp}` / `lua_platform_content_creatures.cpp`: upstream replaced
  `wound_type::healing_time_` with progress timers; Lua's `healing_min_turns`/`healing_max_turns`
  now build and register an equivalent `MAIN_TIMER` + `NATURAL_HEALING` timer
  (`<id>_lua_main_timer`), unregistered on transaction rollback.
- `src/melee.cpp`: kept the fork's block-roll debug block (as on `master`, logging only),
  `src/monmove.cpp`, `src/vehicle_autodrive.cpp`, `src/main_menu.cpp`, `src/overmap_worldgen.h`,
  `src/wound.h` merged keeping fork behaviour and upstream's include/structure changes.

### Fork changes after the merge (user request)

- #89655 rework: instead of stopping viewport drawing (blank/stale screen), `game::draw()` now
  blits a cached copy of the last rendered terrain viewport while `activity_limits_rendering()`
  holds (`src/sdltiles.cpp`: `capture_terrain_viewport` / `draw_cached_terrain_viewport`), and
  keeps drawing the sidebar. First blocked frame falls through to a normal draw to capture a
  clean frame; removed the render guard from `cata_tiles::draw()`; `doc/PLAYER_ACTIVITY.md`
  updated. Also clears transient popups drawn over the viewport (#89696).
- `src/npcmove.cpp` / `src/npc.h`: `npc::update_path` memoizes a failed routing (destination +
  turn) for 5 turns instead of re-running A* every tick (non-forced calls).
- Comment tip #1 (moving-vehicle targets via level-cache vehicle list) was already covered by
  the fork's cached `get_moving_vehicle_targets` carried over from the merge.
- `.github/copilot-instructions.md` (upstream #83311) deleted by the user.

### Repairs needed for a green build

- `src/lua_platform_content_creatures.cpp`, `src/lua_platform_registry.cpp`, `src/bodypart.h`,
  `src/wound.{h,cpp}`: upstream removed `wound_type::healing_time_` and
  `body_part_type::legacy_id`; adapted the Lua content layer (see merge decisions above).
  Committed as `77893230c0`.
- `build_release.cmd` / `.zed/tasks.json` still point at Visual Studio 2022 **Professional**,
  which is not installed on this machine (only 2022 Build Tools + pre-populated
  `msvc-full-features/vcpkg_installed/x64-windows-static/x64-windows-static`). Green build was
  produced with BuildTools `vcvarsall x64` plus explicit `CL=/I...\include`,
  `LIB=...\lib` and `LINK=/LIBPATH:...\lib <vcpkg libs>` set in a temp batch file, then
  `msbuild msvc-full-features/Cataclysm-vcpkg-static.vcxproj /p:Configuration=Release /p:Platform=x64 /m`.

### Build

Full Release x64 MSVC build via Build Tools (see above): `Build succeeded`, 0 Warning(s),
0 Error(s), `cataclysm-tiles.exe` rebuilt. `just sync-build` itself fails at once here because
`build_release.cmd` references the missing Professional install.

## 2026-11-22 — upstream `90f1030052` (106 commits)

Branch `sync/upstream-2026-11-22` · 0 reverted · build: **ok** (0 errors, 0 warnings, 2m19s incremental)

### Reverted

(none this sync — the user dropped the #89569 revert from the plan before applying anything)

### Merge decisions

- Clean auto-merge of the 106-commit range; conflicts resolved in `feral_humans.json`,
  `overmap_special/specials.json`, `character.h`, `character_health.cpp`, `magic_spell_effect.cpp`,
  `map.cpp`, `melee.cpp`; fork behaviour kept where it overlapped.

### Repairs needed for a green build

- `src/map_cache.cpp`: upstream split `map.cpp` into per-concern translation units; the fork's
  3-parameter `build_map_cache` (with the deferred-FoV/`skip_seen_cache` path) was not carried into
  the new TU, so the declaration in `src/map.h` and the call in `src/do_turn.cpp` no longer matched.
- `src/lua_platform_content_items.cpp`: `lua_platform_iuse_actor::use` still used the pre-refactor
  `item &` parameter while `iuse_actor::use` now takes `item_location &`.
- `src/lua_platform_content_creatures.cpp`: `wound_fix::skills` became `std::vector<wound_skill>`;
  wound-fix skill lists now build via the `wound_skill` aggregate.

### Build

`just sync-build` → `Build succeeded`, 0 Warning(s), 0 Error(s), 2m19s (incremental over existing deps).

### Not reverted

- #89569: user instruction — “just don't revert that one afterall”.

## 2026-11-08 — upstream `ecb1ef6bc9a` (5 commits)

Branch `sync/upstream-2026-11-08` · 4 reverted · build: **ok** (0 errors, 0 warnings, 5m08s)

### Reverted

| commit | PR | why |
|---|---|---|
| `24937c383a` | #89113 | "I don't want to talk to you": factions that dislike you refuse dialogue, locking content behind a relationship check |
| `479c53263b` | #89176 | "more sanify" shrank vehicle part volumes (frames 85 → 5 L, inflatable sections 85 → 15 L) and dropped the wooden bench size |
| `0c85a4e70f` | #88949 | "they kill it they own it": corpse ownership by killer, plus camp theft warnings |
| `c01b3534b6` | #81191 | the vehicle size removal itself: restores seat and part volumes |

### Not reverted

| commit | PR | why |
|---|---|---|
| `121ee8f6cb` | #88312 | already reverted by `0bc66cde7f`; the bandit NPC classes are present |
| `ec4d0bb086` | #88488 | already behaviourally reverted: `get_morale_level` ignores its `raw` flag and `display` ignores its `Character` argument, both left over from that PR. Reverting the merge would only reshape the API |
| `6e2bd21f6b` | #88912 | skipped: purely additive (144 insertions, 0 deletions) and *is* the JSON item modification for post-process generators, which you asked to keep |
| `64a654bb3f` | #88956 | already reverted by `79529b511b`. The option exists (`CBM_SLOTS_ENABLED`, external option, default false = unlimited) but its "on" path capped every bionic limb at zero, because the revert also stripped the per-limb slot data. Restored upstream's slot values so both settings work |

### Merge decisions

- Clean merge, no conflicts (5 commits: tentacle claws, Experienced scenario part 1, three initial commits).

### Repairs needed for a green build

- `src/lua_platform_*.cpp` (7 files): updated to current upstream APIs — `visit_items` now
  takes a `const item_location &`, `Character::all_items_loc()` was removed,
  `item::link_data::s_bub_pos` became `s_abs_pos`, `outfit::visit_items` needs the wearer,
  `bye_message_override` moved to per-NPC snippets, and body-part flag lists are vectors.
  Only Lua-visible behaviour change: the `bye_message` content field is now inert.
- `src/faction.{h,cpp}`: restored `faction::guaranteed_hostile()`. Reverting #88949 dropped
  it, but `npcmove.cpp` still calls it (added later by `e76a1f4585`), so the revert alone
  left the tree uncompilable. The rest of #88949 stays reverted.

### Build

`just sync-build` → `Build succeeded`, 0 Warning(s), 0 Error(s), 5m08s. Binary at the repo
root (`cataclysm-tiles.exe`), not yet run in game.
