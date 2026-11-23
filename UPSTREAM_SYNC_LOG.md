# Upstream sync log

Newest first. One section per sync; the procedure lives in `.agents/skills/cataclysm-sync/`
and the commands in `.justfile` (`just sync-*`).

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
