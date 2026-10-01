# AI / map performance profiler

This fork ships an opt-in, in-engine profiler for the per-turn AI and map work
that dominates CPU time when many monsters/NPCs are loaded.  It is designed to
attribute time to individual phases (`monmove`, `monster::plan`,
`creature_tracker::find_reachable`, EOC activation, map caches, ...) without an
external profiler, and to be free when disabled.

## Pieces

| File | Purpose |
|---|---|
| `src/perf.h` / `src/perf.cpp` | `cata_timer`: hierarchical RAII microsecond timer. Aggregates duration/count/children by name. |
| `src/ai_profile.h` / `src/ai_profile.cpp` | Opt-in wrapper: `AI_PROF_SCOPE`, `ai_profile::count`, `ai_profile::dump_and_reset`. |

`ai_profile::enabled()` is a cached global set once per turn from the
`AI_PROFILE_TIMERS` option.  When disabled, every helper is a single branch, so
shipping/Release builds are unaffected.  Scopes and counters must only be used
on the main thread (the timer maps are not thread-safe; worker threads do not
call them).

## Options

All live on the **Debug** and **Performance** options pages.

| Option | Default | Effect |
|---|---|---|
| `AI_PROFILE_TIMERS` | off | Enables the profiler; dumps aggregated timings/counters to `config/debug.log` once per in-game hour. |
| `DISABLE_NPC_PROCESSING` | off | Disables NPC **and** monster AI (the whole `monmove()` pipeline).  For A/B performance tests. |
| `LAZY_ACTIVITY_FOV` | on | Skips the avatar field-of-view rebuild while a long activity (sleep/wait/craft/read) runs. |
| `PARALLEL_SCENT_UPDATE` | on | Runs scent diffusion on the worker pool (requires multithreading). |
| `PARALLEL_SHADOWCASTING` | on | Runs the shadowcasting octants on the worker pool (requires multithreading). |
| `MULTITHREADING_ENABLED` | off | Master switch for the persistent thread pool.  The `PARALLEL_*` options do nothing while this is off. |
| `THREAD_POOL_WORKERS` | 0 (auto) | Worker count (`hardware_concurrency - 1`). |

`AI_PROFILE_TIMERS`, `PARALLEL_*` and `MULTITHREADING_ENABLED` are
restart-required; the rest apply immediately.

## Using it

1. Set **AI performance profiler** (`AI_PROFILE_TIMERS`) to true.
2. Reproduce the situation (e.g. wait/craft in a horde).
3. Read `config/debug.log`; once per in-game hour you get a block like:

   ```
   === AI profile (in-game hour) ===
   game::monmove: 16824839us (avg: 4673us) (count: 3600)
     monmove.monster: 16145722us (avg: 15us) (count: 1040400)
       monster::move: 8746066us (avg: 9us) (count: 928866)
         monster::move.can_move_scan: 1977873us (avg: 2us) (count: 868729)
   counter mattack.attempt.PARROT_AT_DANGER: 26579
   === end AI profile ===
   ```

   Indentation is the dynamic call hierarchy; each line is total µs, average per
   call, and call count for the hour.

### Caveats

* **The profiler perturbs.**  At ~1 M calls/hour per scope, the timer
  construction itself costs on the order of a second per hour.  For true
  wall-clock numbers use the Visual Studio Performance Profiler (CPU Usage) or
  a WPA/ETW capture, or run with `AI_PROFILE_TIMERS` off.
* Do not put `AI_PROF_SCOPE` in the innermost hot loop (per creature/tile); use
  `ai_profile::count` there instead.  (An earlier per-special-attack scope was
  removed for exactly this reason.)
* The dump runs at an in-game hour boundary with no scope active, so it is safe
  to clear the timer maps.

### Adding instrumentation

```cpp
#include "ai_profile.h"

{
    AI_PROF_SCOPE( "some::phase" );   // timed while this block runs
    do_the_work();
}
ai_profile::count( "some::counter" ); // flat counter, no timing
```

Use dotted names to build a hierarchy (e.g. `monster::move.can_move_scan`).

## What the profiler found (and what was fixed)

Measured per in-game hour during a large horde (~250 monsters) on Release/VS:

| Metric | Before | After |
|---|---|---|
| Wall-clock per in-game hour | ~175 s | ~27 s |
| `PARROT_AT_DANGER` / `find_reachable` | 34 s / 648 M creature visits | ~0.45 s / ~3.8 M |
| `map::get_moving_vehicle_targets` | 35 s | ~0.15 s |
| seen cache rebuild (`cast_zlight`) | ~3600×/hr (~32 s) | ~12×/hr (~0.45 s) |
| `map::process_fields` | 9–22 s | ~0.9 s |
| `char::process_eocs` | ~4 s | ~0.7 s |
| `monmove` | 111–114 s | ~16 s |

Fixes applied, in order:

1. **Bounded reachable scans** — added a `max_range` overload to
   `creature_tracker::find_reachable`; `parrot_at_danger` passes the parrot's
   vision range.
2. **`PARROT_AT_DANGER` throttle + data** — a minimum attempt cooldown on the
   no-danger path, and every data cooldown below 100 raised to 100 (core +
   Magiclysm / MindOverMatter / Xedra / XedraWood).
3. **Per-turn moving-vehicle cache** — `map::get_moving_vehicle_targets` no
   longer re-enumerates every vehicle for every monster.
4. **Seen-cache invalidation** — `on_field_modified` only dirties transparency
   when the field actually changes sight blocking (`field_type::is_transparent_at`).
5. **Lazy activity FoV** (`LAZY_ACTIVITY_FOV`) — the avatar's field-of-view
   cache is not rebuilt every turn while an activity runs.
6. **Lightmap invalidation** — `do_turn` only marks the lightmap dirty when the
   quantized natural light level actually changes.
7. **Parallel scent and shadowcasting** (`PARALLEL_SCENT_UPDATE`,
   `PARALLEL_SHADOWCASTING`) — opt-in worker-pool execution; shadowcasting uses
   an atomic float-max for the cache writes.
8. **Xedra anathema EOC** — reordered the condition so the cheap
   `u_monsters_nearby` check short-circuits the ~60 `u_near_om_location`
   overmap lookups that ran every second.
9. **Monster movement** — the neighbour scan checks tile occupancy before the
   terrain passability queries; removed a per-turn error backtrace for the
   benign, self-correcting "critter can't move to its location" case.

## Remaining hot spots (for future work)

With the profiler off, the largest remaining items are roughly flat:
`monster::process_turn` (`Creature::process_turn` effects/speed),
`monster::plan`, `monster::move` (`apply` + neighbour scan),
`mon_info_update` (`Character::get_visible_creatures`), and
`map::process_fields`.  The next large lever would be a Bright Nights style
parallel monster-planning split (`compute_plan` on workers, apply on the main
thread); see `msvc-full-features/THREADING_PLAN.md`.
