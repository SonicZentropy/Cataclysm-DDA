# Upstream sync log

## 2026-11-07 — upstream f29f6085 (750 commits)
Branch `playbooks/upstream-sync-48f239` · status `completed` · 12 reverted, 1 deferred

Merge commit `c6da1a5f2c`, base `d3210aba`. ~74 conflicts: the bulk of the JSON/data churn
auto-resolved or was resolved mechanically; 4 held C++ files (`src/map.cpp`, `src/map.h`,
`src/lightmap.cpp`, `src/melee.cpp`) were resolved after human answers. Vision/scene-cache
rewrite taken as upstream's base with the fork's performance pass re-applied on top;
`src/melee.cpp` kept the fork's hardcoded mutation attack. `src/do_turn.cpp` and
`src/melee.cpp` auto-merged to upstream's shape and silently dropped fork hooks — both
needed hand edits (`do_turn.cpp` was not in the held set). Tree clean, `MERGE_HEAD` gone,
no conflict markers anywhere.

### Commits in this sync

Read top to bottom in history order (oldest first):

| commit | what it is | what it restores / does |
|---|---|---|
| `c6da1a5f2c` | merge of upstream f29f6085 | 750 commits; vision/scene-cache rewrite + fork perf pass re-applied, fork mutation attack preserved |
| `6e4ce268fc` | revert #89201 | earth autodocs de-obsoleted, 59-line microlab special-tile mapgen back |
| `b80b083867` | revert of unibody `INITIAL_PART` removal | `frame_steel`/`frame_alloy` installable again |
| `101099260f` | revert #89049 | `CLIMBABLE` back on guardrails/railings — zombies no longer walk through them |
| `e5991b080c` | revert of speedway damaged tires | `tire_defects` group gone from wheels, barriers spawn clean tires |
| `79529b511b` | revert #88956 | CBM slots off by default again, `bionic_installation_issues` early-out back; `data/mods/cbm_slots/` stays deleted |
| `3292341842` | revert #88958 | 109-line `mil_surplus` item group and its spawn lists back |
| `f8617a609c` | revert #88926 | `hdframe` / `foldxlframe` recipes back |
| `cf3410a01d` | revert #88934 | creek beds back to real `stick`s |
| `45663fd6f3` | revert #88823 | survivors can install non-improvised frames again |
| `e529a8e5c1` | revert #88520 | small/large repairkits un-obsoleted, spawns off `guns_toolbox` |
| `f05a3b8017` | hand commit | butter edible again (`INEDIBLE` dropped from `flags`) |
| `3ad1cf143b` | merge fix | restored code the resolution dropped: `basecamp.cpp`, `character_morale.cpp`, `do_turn.cpp`, `map.cpp`, `savegame_json.cpp` |
| `f0890b42a9` | merge fix | platform food remainder derived from the consumed portion (`basecamp.cpp`) |
| `441c6279ed` | erroneous revert | reverted #89367 Prozac by mistake |
| `b9c74e71a4` | undo of `441c6279ed` | Prozac revert undone — net zero vs `441c6279ed^`, `med.json` only |

`441c6279ed` + `b9c74e71a4` net to zero: **#89367 is deliberately not reverted**. If you
see the `Revert "Remove amphetamine addicition..."` subject in history, it is dead weight
cancelled by the `Reapply` commit right above it. Nothing else was touched by that pair.

### Reverted
| commit | PR | why |
|---|---|---|
| `6e4ce268fc` | #89201 | content removal: obsoletes earth autodocs (furniture-medical obsoletion stubs) and deletes the 59-line microlab special-tile mapgen — **`-m 1`** |
| `b80b083867` | — | capability removal: unibody frames lose `INITIAL_PART` (frame_steel/frame_alloy), player can no longer install them |
| `101099260f` | #89049 | capability removal: guardrails + railings lose `CLIMBABLE` so "zombies able to move through guardrails" — threat buff, player shortcut removed |
| `e5991b080c` | — | tedium/threat: `tire_defects` fault group added to wheel items + speedway barrier spawns damaged tires — BOYD: "No wheel/tire damage" |
| `79529b511b` | #88956 | option/agency removal: CBM slots mainlined, `CBM_SLOTS_ENABLED` no longer read in src (`bionic_installation_issues` early-out deleted) — human: "i hate CBM slots and don't want them to be the default" |
| `3292341842` | #88958 | content removal: deletes the 109-line `mil_surplus` item group and its spawn lists — **`-m 1`** |
| `f8617a609c` | #88926 | content removal: `hdframe` and `foldxlframe` recipes deleted (−44 lines) |
| `cf3410a01d` | #88934 | nerf: creek beds swap `stick` (10) for `stick_common` (9) — useful sticks rarer |
| `45663fd6f3` | #88823 | capability removal: survivors can only install improvised frames |
| `e529a8e5c1` | #88520 | content removal: small/large repairkits obsoleted (workshop.json −106, recipes/toolsets trimmed), spawns replaced by `guns_toolbox` |

The run's count of 12 is these 10 plus `f05a3b8017` (butter, not an upstream revert) and
`441c6279ed` (the Prozac revert that was undone — deferred in the end, see below).

### Deferred to you
| commit | PR | why |
|---|---|---|
| `1179f11249` | #89367 | Prozac loses `addiction_potential 5` + `addiction_type amphetamine` — human: "prozac should still create addiction"; **deliberately not reverted** (the revert of it in history was undone by `b9c74e71a4`, net zero). Clean 2-line change, `med.json` only, if you ever want it. |

### Considered, kept
| commit | PR | why |
|---|---|---|
| `8edda0b407` | #89174 | **NOT reverted** — MindOverMatter pyrokinesis cauterize genericization; human wants it. Only 2 files (`powers/pyrokinesis_eoc.json` −524, `obsolete/eocs.json` +31) and **every hunk is pyrokinesis** — nothing non-pyrokinesis rides along |
| `c7e8dd5fbd` | — | seasoning check switched to `you.allergy_type(it).is_null()` — bugfix, keep as-is; unrelated to any revert in the final set |
| `9d956889bc` | — | innawood butter-churn recipe autolearn (only `data/mods/innawood/recipes/tool.json`) — adds content, keep |
| `b5b415a023` | — | the "build your own sandwich" rework that made butter/peanutbutter/cooking oil `INEDIBLE`; **not a candidate** (human: fix butter by hand) — see follow-ups |
| `0c35fe38da`, `6f216425c5`, `3defba1905`, `83da36391f`, `a2483e1dff`, `7c38b59bee`, `0b6f500aad`, `4b9e2191c3`, `7a77ea2ee8`, `49e8c1e696` | #88827/#88919/#88961/–/#89063/#89072/–/#89165/#89193/#89445 | dropped by the human in the panel — not candidates, not re-argued |

Examined 739 other commits: 583 non-merge + 167 merge subjects scanned across the whole
750-commit range; diffs read for the 11 candidates, the three merge edge cases, and the
butter/seasoning chain; everything else scored as fixes/refactors/perf/content/translations.

### Edge cases
- **Butter = manual follow-up, not a revert.** Do not revert any upstream commit for it and
  do not expect it in `candidate_shas`. The editor's separate hand commit should edit
  `data/json/items/comestibles/dairy.json`, item `butter`,
  `"flags": [ "NO_AUTO_CONSUME", "INEDIBLE" ]` → `"flags": [ "NO_AUTO_CONSUME" ]` (keep
  `fun`, keep the fork's `EOC_BUTTER_NAUSEA` block and its `//COMMENT` is optional). The
  same `INEDIBLE` treatment sits on `peanutbutter`
  (`data/json/items/comestibles/nuts.json`) and `cooking_oil`
  (`data/json/items/comestibles/drink_other.json`) if the human later wants all spreads
  edible — today they named butter only, so leave the other two alone. **Done** as
  `f05a3b8017`.
- **`8edda0b407` is excluded** — confirmed: not in `candidates` / `candidate_shas`. Its diff
  is 100% MindOverMatter pyrokinesis (pyrokinesis_eoc.json + obsolete/eocs.json); it carries
  nothing non-pyrokinesis worth watching.
- **`65e723deb2` and `4f7e516ba7` marked `-m 1`**, but note both objects have a *single*
  recorded parent in this repo (`git rev-list --parents -n1` → 1 parent) despite the "Merge
  pull request" subject. Git 2.45 accepts `-m 1` on a single-parent commit and silently
  ignores the mainline, so `git revert -m 1 <sha>` is safe either way.
- **`64a654bb3f` CBM slots, data side:** nothing needs restoring.
  `data/core/external_options.json` already has `CBM_SLOTS_ENABLED: false` and both mod
  overrides already exist — `data/mods/XedraWood/external_options_and_monster_adjustments.json`
  (true, "magical tattoos") and `data/mods/aftershock_exoplanet/options.json` (true) — all
  present before this sync at `d3210aba` and untouched by it. The revert's only data hit is a
  modify/delete conflict on `data/mods/cbm_slots/modinfo.json` (+ `game_balance.json`): the
  fork deleted that mod during the merge, so resolve by **keeping them deleted**; the option
  flip comes from core, not the mod. src conflicts: none. The revert also drops the
  `bionic_slots` values added to robotic limbs in `mutations/limbs_bionic.json` — correct,
  they are inert with slots off. **Final state: `data/mods/cbm_slots/` deleted on purpose,
  option restored in src, default `false`.**
- **Other predicted conflicts** (all mechanical, resolved by the order above): `c19e95bc96` →
  `data/json/npcs/NC_JUNK_SHOPKEEP.json` (fork re-linted/reordered the file);
  `a68ad093f6` → `recipes/nested.json` + `recipes/recipe_vehicle.json` (both shared with
  `1cdfa03591`, so revert `1cdfa03591` first); `65e723deb2` →
  `mapgen/gas_stations/gas_station_bunker.json` (later upstream mapgen edits). Clean reverts
  otherwise: `e065bc5b2a`, `1cdfa03591`, `fc7b6502cf`, `27de780e67`, `7b5c5cd957`,
  `4f7e516ba7`, `1179f11249`.
- **Left alone per human instruction** (not candidates, not judged): `7f225f5c66` (body-part
  bleeding), the 0.F–0.I savegame-compat series `d64b8f9ffb` / `e1a94fbab9` ("remove 0.G
  compatibilities") / `ff91f4a331` / `8cfd862951`, `6f9bf2d019` (slime omnicellular parts).

### Verification
- JSON: 2700 changed JSON files parsed with `json.load` (utf-8-sig). 2699 parsed; 1 failure:
  `.zed/tasks.json` — `Expecting value: line 1 column 1 (char 0)` (JSONC with leading `//`
  comments, known/not dirty). `mods/BlazeIndustries/recipes/blaze_construction_recipes.json`
  carries a UTF-8 BOM (strict parse fails, BOM-stripped parse OK; known/not dirty).
- Conflict markers: 0 (`git grep -n -E '^(<<<<<<<|>>>>>>>)' -- .` returns nothing).
- Tree: `git status --porcelain` empty; `git rev-parse -q --verify MERGE_HEAD` finds nothing
  (exit 1) → no merge in progress.
- basecamp.cpp:505: PASS — `requested` (calories only) minus `camp_food_portion::total()`,
  `operator-=` is entry-wise, `ensure_positive()` clamps calories and drops vitamins <= 0;
  full consumption leaves `left` empty so the guard does not fire; a real shortfall leaves
  calories > 0 so it fires, rolls back to `before` (a copy of the real `_food_supply`) and
  returns the unchanged error string. Unrequested vitamins taken by `consume_food_supply`
  become negative entries that `ensure_positive()` deletes — harmless, no false failure.
- Prozac: PASS — med.json parses; `prozac` has neither `addiction_potential` nor
  `addiction_type`; `441c6279ed` + `b9c74e71a4` net to zero
  (`git diff --quiet 441c6279ed^ HEAD -- med.json` clean) and touched no other file, so no
  other item's addiction data changed.
- Structure: PASS — all 10 approved reverts + `f05a3b8017` + `c6da1a5f2c` + `f0890b42a9` +
  `b9c74e71a4` are ancestors; `CBM_SLOTS_ENABLED` read in `src/bionics_ui.cpp` and
  `src/bionics.cpp:2870` (option at `data/core/external_options.json:137`); `t_guardrail`
  has `CLIMBABLE`; butter flags `[ "NO_AUTO_CONSUME" ]` with no `INEDIBLE`.
- Verdict: clean (known/accepted: `.zed/tasks.json` JSONC, BlazeIndustries BOM, `wheel.json`
  `tire_defects`, Prozac not reverted).
- Build: **no exe produced.** The host is offline (vcpkg `curl` error 7, 23 ports would need
  source builds, cold tree, no `objwin/` and no `vcpkg_installed`), so nothing was linked or
  run here. Build was verified as a syntax-only `cl /Zs` pass over the 8 C++ files changed by
  this sync (map.cpp, do_turn.cpp, savegame_json.cpp, character_morale.cpp, basecamp.cpp,
  bionics.cpp, bionics_ui.cpp, item_info.cpp) — all rc=0, no errors — plus ~177 other changed
  `.cpp` files earlier in the run. The human tested the branch themselves and called it
  `looks_good`.
- Run failure: none (`run_status: completed`).

### Worth manual testing
- Mutation attacks: `Character::mutation_attacks()` via `mut_atk.hardcoded_effect` — the
  restored `hardcoded_mutation_attack()` + the 5 trait ids (`ARM_TENTACLES`,
  `ARM_TENTACLES_4`, `ARM_TENTACLES_8`, `BEAK_PECK`, `CLAWS_TENTACLE`) were re-wired by hand
  into an auto-merged file; bite/claw/tentacle attacks should still fire.
- `LAZY_ACTIVITY_FOV` / `skip_seen_cache`: avatar FOV not rebuilt during a long activity, and
  skipping the seen-cache rebuild must not leave a stale cache (`avatar_fov_*` /
  `seen_cache_generation` are not advanced on the skip path, so the next build re-casts).
- Camp food escrow: `basecamp.cpp` food remainder path (`requested - consumed`, rollback on
  shortfall) — one fix commit touched it twice.
- CBM slots: bionics install/removal UI with `CBM_SLOTS_ENABLED` false.

### Follow-ups (left alone on purpose)
- `data/mods/BlazeIndustries/recipes/blaze_construction_recipes.json` has a UTF-8 BOM from
  upstream `85e7f7b9ff`, which breaks that mod's load. Strip the BOM.
- `data/json/items/vehicle/wheel.json` still carries 8 `tire_defects` entries from
  `b2ae36d1fd` (#87250), which was not in the approved revert set. The speedway barrier
  revert only removed the spawn-side half.
- Butter's adjacent `//COMMENT` ("cannot be eaten directly") is now stale, and `raw_butter`
  `copy-from`s `butter`, so raw butter is edible too.
- `peanutbutter` (`comestibles/nuts.json`) and `cooking_oil`
  (`comestibles/drink_other.json`) still have `INEDIBLE` — only butter was fixed.
- Not attempted, not judged: body-part bleeding `7f225f5c66`, the 0.F–0.I savegame-compat
  strip (`d64b8f9ffb`, `e1a94fbab9`, `ff91f4a331`, `8cfd862951`), slime limbs `6f9bf2d019`,
  and the 10 commits the human dropped from triage.
