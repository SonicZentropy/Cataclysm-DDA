# BOYD ← Cataclysm-BN Multithreading Port Plan

Status: **DRAFT — awaiting approval.** Nothing in the source tree has been modified.
Written: 2026-09-07.

This document records the findings of the BN threading research and the agreed port
plan. It is the single source of truth for the project until the port is complete.

---

## 0. Confirmed scope (decided with user)

- Target: the **BOYD** fork (`Z:\workspace\Cataclysm\Cataclysm-BOYD`), which is a
  Cataclysm-DDA-based fork. Source of truth for threading: **Bright Nights** (`Cataclysm-BN`).
- **First step = bump to C++23.** User performs this manually inside JetBrains Rider
  (Windows + MSVC). Full instructions in §1. Everything else is blocked on it,
  because the ported code depends on `std::latch` and `std::atomic_ref` (C++20) and
  BN's code is written against C++23 (`std::ranges`, views, designated initializers).
- **Keep BOYD's single-global `overmap_buffer` / single `MAPBUFFER`.** Do NOT port the
  BN per-dimension registries (`mapbuffer_registry`, `overmapbuffer_registry`,
  `dimension_id` plumbing). Those exist for multi-world/multi-dimension parallel I/O,
  which BOYD does not have. The threading ports onto the single buffers.
- **Keep BOYD's quad-file `.omt` JSON saves.** No SQLite, no parallel save, no
  serialization-performance work. The lazy-load pipeline only *reads* via new worker
  paths; the write path stays exactly as it is today.
- **Port the lazy-loading pipeline** (`submap_load_manager`, mapbuffer progressive
  preload, deferred worker mapgen) — this is the headline performance feature.
- **Port the per-turn compute parallelism** (monster planning, map cache/vision,
  lightmap, shadowcasting, scent) gated by restart-required options, **ON by default**.
- New threading options get a master kill-switch (`MULTITHREADING_ENABLED`) to disable
  everything at once, plus per-feature toggles.
- Out of scope: save/load performance, SQLite, dimension registries, parallel save().

---

## 1. C++23 bump — Windows / MSVC / JetBrains Rider (USER ACTION)

BOYD's language standard is set in exactly one place for CMake (what Rider builds) and
one place for the legacy Makefile. The MSVC/Clang toolchain files do NOT override it
(verified: `build-scripts/MSVC.cmake`, `build-scripts/windows-tiles-sounds-x64-msvc.cmake`
contain no `/std:` flags).

### 1.1 Change the standard

Edit `CMakeLists.txt:270`:

```cmake
set(CMAKE_CXX_STANDARD 23)   # was 17
set(CMAKE_CXX_STANDARD_REQUIRED ON)
```

Optional but recommended for consistency (only matters if you ever build with `make`
on any platform), edit `Makefile:530-533`:

```make
  CXX_STD = -std=gnu++23    # line ~530 (MinGW/msys branch)
  CXX_STD = -std=c++23      # line ~533 (other branch)
```

Do NOT add `set(CMAKE_CXX_EXTENSIONS OFF)` unless you want strict ISO mode; BOYD's
existing code compiles fine with the default (extensions on).

### 1.2 Reload / reconfigure in Rider

1. After editing `CMakeLists.txt`, Rider usually pops a "CMake files changed — reload?"
   banner. If not, open **View → Tool Windows → CMake** and click **Reload CMake Project**
   (circular-arrows icon) in that window's toolbar.
2. **Gotcha:** changing the standard changes the compiler *flags*, and CMake caches
   them. A plain reload frequently does **not** regenerate the build. To be safe:
   delete the build directory for your preset(s) and reconfigure from scratch —
   `CMakeLists.txt:270` → binaryDir is `out/build/<presetName>` (see `CMakePresets.json`).
   Full rebuild is strongly recommended after a standards bump (stale object files can
   silently mix old/new standard code).
3. Restart Rider's build. If you use multiple presets (`windows-tiles-sounds-x64-msvc`,
   `windows-tiles-sounds-x64-clang-cl`, …), bump + rebuild each one you use.

### 1.3 Toolchain requirements

- **CMake**: `cmake_minimum_required(VERSION 3.20)` (CMakeLists.txt:1). For MSVC, CMake
  needs **≥ 3.28** to emit the exact `/std:c++23` flag; older CMake emits
  `/std:c++latest` instead, which is functionally C++23 for us and acceptable. Rider's
  bundled CMake is ≥ 3.28 in current versions.
- **MSVC toolset**: needs **VS2022 17.7+** (cl 19.37+) for `/std:c++23`; **17.9+
  (19.39+)** recommended so post-C++20 lib features (`std::print`, `std::ranges::to`,
  `<atomic>` improvements) are complete. Older MSVC falls back to `/std:c++latest`.
- **clang-cl preset** (`windows-tiles-sounds-x64-clang-cl`): needs **Clang 17+**.

### 1.4 Verify the bump actually took

After configure, the compile command lines must contain `c++23`/`std:c++23` (or
`c++latest`). Easiest checks:

- In Rider's **Build** tool window, look at a compiled `.cpp` line for
  `/std:c++23` (MSVC) or `-std:c++23` (clang-cl via `-Xclang`).
- Or after configure, in a terminal from the repo root:

  ```pwsh
  rg -i "std(:?[:=]|c\+\+|:)" "out/build/<preset>/CMakeCache.txt"
  ```

- Optionally confirm toolset version: `cl` (from a **x64 Native Tools** prompt) prints
  `Version 19.3x`.

### 1.5 Notes

- No dependency rebuild is required: vcpkg/native libs are ABI-stable across standards
  for the same toolset, and the standard only affects translation of BOYD's own code.
- The bump itself should require **zero source edits** — BOYD is clean C++17, and C++17
  code is forward-compatible with C++23. Report any errors you hit; the port starts
  after the bump builds.

---

## 2. How BN's threading hangs together (mental model)

One global, persistent, lazily-started thread pool of `hardware_concurrency()-1`
workers. Worker threads are tagged via `is_pool_worker_thread()` thread-locals; they get
their **own RNG seed** and **re-run Windows crash handlers** (per-thread signals). All
game threads serialize access to shared structures via locks (details §3). Work happens
in two shapes:

1. **Barrier/parallel batch** (`parallel_for`, `parallel_for_chunked` using
   `std::latch`): used for per-turn compute (monster plans, lightmap, shadowcasting,
   scent, map cache). Shares the main thread too. Async `submit_returning()`/futures are
   used when the result is consumed later (progressive submap loading).
2. **Long-lived async queues** (`submap_load_manager`, `mapgen_async`): workers do disk
   preload / border mapgen; results are reaped on the main thread every turn. Anything
   main-thread-only (Lua, auto-notes, some destruction) is deferred via
   `drain_pending_*()` + `run_deferred_*()`.

Invariants BN establishes (must be preserved):

- No Lua API calls from workers (Lua 5.4 not reentrant) → BOYD has **no in-game Lua**,
  so this whole concern disappears except auto-notes.
- `safe_reference<T>` record structures touched by worker mapgen are mutex/atomic
  guarded (or destruction deferred to main thread).
- Submaps already resident must not be destroyed on a worker → `pending_destroy_submaps_`
	+ `drain_pending_submap_destroy()`.
- `weak_ptr_fast` refcounts are non-atomic → monster iteration for plan-splitting is
  done on the main thread; only the *plans* are computed on workers.
- Sound raised from workers is dropped (map sound cache is main-thread-only and
  meaningless for un-seen tiles).
- Parallel execution is intentionally **non-deterministic** in ordering; seeds are still
  per-worker deterministic. Single-player is unaffected.

---

## 3. BN threading inventory (by subsystem, with file:line)

### 3.1 Core infrastructure `thread_pool.{h,cpp}`
- `cata_thread_pool`: persistent workers = `hardware_concurrency()-1`; `submit()`,
  `submit_returning()` (packaged_task wrapped in shared_ptr → `std::future`), bounded
  queue + cv in `worker_loop()`. Latest versions initialize 0 workers = full serial
  fallback when disabled.
- `parallel_for(begin,end,f)` — dynamic split across workers, `std::latch`.
- `parallel_for_chunked(begin,end,chunk,f)` — fixed-size chunks (monster planning).
- `is_pool_worker_thread()` — thread_local, gates main-thread-only work everywhere.
- Workers call `init_crash_handlers()` + `rng_set_worker_seed()` at startup
  (`thread_pool.cpp:47-56`).

### 3.2 Config `options.cpp` / `cached_options.{h,cpp}`
- Options group (performance/multithreading): `MULTITHREADING_ENABLED`,
  `THREAD_POOL_WORKERS`, `PARALLEL_MONSTER_PLANNING`, `MONSTER_PLAN_CHUNK_SIZE`,
  `PARALLEL_MAP_CACHE`, `PARALLEL_SCENT_UPDATE` (`options.cpp:2548-2600`), all
  restart-required; prereqs → `MULTITHREADING_ENABLED` (2596-2600).
- Cached read-only globals in `cached_options.cpp:49-53`: `parallel_enabled`,
  `parallel_monster_planning`, `monster_plan_chunk_size`, `parallel_map_cache`,
  `parallel_scent_update`; refreshed at world load (`options.cpp:4492-4498`).
- `LAZY_BORDER` option (`options.cpp:2626`) gates the lazy-border worker mapgen.

### 3.3 RNG `rng.{h,cpp}`
- Main thread keeps the global engine; each worker gets a thread_local engine, seeded by
  `rng_set_worker_seed()` (`rng.cpp:145-170`). Prevents cross-thread RNG races and keeps
  worker dice rolls deterministic per run.

### 3.4 Debug/logging `debug.{h,cpp}` / `crash.cpp`
- `DebugLogGuard` holds a `std::unique_lock<std::mutex>` so `DebugLog` is atomic per line
  (`debug.h:250-269`); `g_debug_log_mutex`.
- `g_worker_thread_prompts` + `g_worker_prompts_mutex`: error prompts raised on workers
  are queued, and drained on the main thread via `drain_worker_thread_debugmsgs()`
  (`debug.cpp:393,530-535`). Guards interactive `debugmsg` popups off-thread.
- `init_crash_handlers()` re-run per worker (`crash.cpp:237,260`) — Windows signal
  handlers are per-thread.

### 3.5 Shared-state locks
- `overmapbuffer.{h,cpp}`: `std::shared_mutex mutex` over the `overmaps` map; and
  `npc_mutex_`, `extras_mutex_`, `mapgen_args_mutex_` (`std::mutex`). Lock order:
  `mutex` → any child mutex. `read_lock`/`write_lock` helper aliases.
	- `get()` uses double-checked locking (shared, re-check under write, **insert empty
	  before populate** so re-entrant generations don't double-generate) (`cpp:81-115`).
	- `get_or_init_mapgen_args()`: lock-free fast path via `std::atomic_ref<char>` on a
	  plain `char init_flag` (`cpp:906-929`; `overmap.h:320-331,483-488`).
	- Async generation: `generate()` may be spawned with `std::future` on pool workers;
	  `find_all` split into sync/async variants (`find_all_async` + `submit_returning`).
- `overmap_connection.{h,cpp}`: `mutable std::mutex` + `cached_subtypes` LRU; double-
  checked `pick_subtype_for()` (road/genconnection cache is mutated during mapgen).
- `safe_reference.h`: `records_by_pointer`/`records_by_id` guarded by `records_mutex`
  (std::mutex); record IDs from `std::atomic<uint32_t> next_id`. Comment states the why:
  *"Worker-thread mapgen creates, merges and destroys items, which adds and removes
  records concurrently with the main thread"* (`safe_reference.h:115-125`). `cache_reference`
  adds a further `reference_map_mutex_`.
- `data_vars_cvt.h:71`: `static inline std::shared_mutex listlock` for the cached
  string→value converter LRU (used by parallel item-simulation paths). **BOYD has NO
  `data_vars_cvt` → skip.**
- `line.cpp:115-118`: `static std::mutex distance_table_mutex` around rl-dist lookup
  table rebuild (parallel monster pathing can trigger it).
- `cata_arena.h`: `pending_deletion_mutex`. **BOYD has NO `cata_arena` → skip.**
- `clzones.cpp:1255-1272`: `g_deferred_zones_mutex` + worker-safe deferred zone list.
- `game.h:1234` + `game.cpp:6005-6023`: `turn_los_blocker_cache_mutex_`
  (`std::shared_mutex`) around the LOS blocker cache.
- `map.h:2381` + `map.cpp:7813-7880`: `skew_vision_cache_mutex` (heap-allocated
  `std::shared_mutex`) guarding the shared vision cache slot (unique write, shared read).
- `game.cpp:450`: `std::atomic<uint32_t> g_npc_friends_dirty_version`.

### 3.6 Mapbuffer concurrency `mapbuffer.{h,cpp}`
- `submaps_mutex_` (`std::recursive_mutex`) guarding the `submaps` map mutation
  (`mapbuffer.h:800`).
- `pending_destroy_mutex_` + `pending_destroy_submaps_` (h:806-807): worker threads never
  destroy submaps; they park discarded unique_ptrs here, drained by
  `drain_pending_submap_destroy()` on the main thread after joining futures (cpp:4322-4329).
- `pending_writes_mutex_` + `pending_writes_` (h:814-815): in-memory write-back cache used
  by `unload_omt()` when evicting non-simulated border omts; flushed only on explicit save.
- `lookup_submap_in_memory()` is now mutex-guarded (worker-safe) (h:663-667).
- `preload_omt(omt_addr)` (cpp:4036-4091): the parallel disk-prefetch primitive.
  Runs **I/O + JSON deserialization outside** `submaps_mutex_`; calls
  `world->read_map_omt()` streaming one omt's JSON; lowers parsed submaps into the buffer
  under the lock; duplicate-resident submaps (skipped via `already_loaded`) are pushed to
  `pending_destroy_submaps_`, not destroyed on the worker. Returns whether it served from
  `pending_writes_` cache.
- `mapbuffer::save()` is parallel over omts (`parallel_for`) with a `delete_mutex` — **NOT
  ported** (§0). The `next_id` atomicity for parallel serialize is therefore also unused.

### 3.7 Lazy-load pipeline `submap_load_manager.{h,cpp}` + `mapgen_async.{h,cpp}`
- `submap_load_manager` manages the simulated-vs-loaded region set. `update()` per turn:
	- **Step 1 (parallel prefetch, cpp:973-1002):** for all z-levels of each newly-simulated
	  OMT, dispatch `MAPBUFFER.preload_omt()` into the pool. On the main thread, after
	  dispatch, `drain_pending_submap_destroy()`.
	- **Step 2 (mapgen):** synchronous mapgen for tiles the player will immediately see
	  (Lua-safe); **lazy-border z-levels** skipped and generated on workers via
	  `submit_returning` into `lazy_omt_futures_` map (h:347; cpp:572-593).
	- Results reaped into reality bubble (cpp:503-528), border work completed on main
	  thread (cpp:487-500); `drain_lazy_loads()` before save/dimension-switch/shutdown.
	- `process_deferred_lazy_border_work()` overlaps lazy-border completion with the render
	  window (used from the render loop).
- `mapgen_async`: `g_hook_mutex`/`g_autonote_mutex` + `std::atomic<bool> g_has_mapgen_hooks`;
  `push_deferred_mapgen_hook()` (from workers), `run_deferred_mapgen_hooks()` +
  `run_deferred_autonotes()` on main thread.
	- **BOYD has no Lua** → the deferred *mapgen-hook* half drops; only the **auto-note
	  deferral** half ports (`auto_note.{h,cpp}` exists in BOYD, `set_discovered()` is its
	  non-thread-safe bit, cf. BN `map_extras.cpp:3039`).
- Worker guards in the mapgen path: `is_pool_worker_thread()` in `mapgen.cpp:255`
  (Lua hook → N/A in BOYD), `map_extras.cpp:3039` (auto-notes), `mapgen.cpp:5963`
  (verify what this one does during the port), `mapgen_constructor.cpp:1215` (verify);
  `sounds.cpp:1872` drops worker-raised sounds.

### 3.8 Per-turn compute parallelism
- Monster planning: `game.cpp:6435-6449` — `parallel_for_chunked` over plannable
  monsters, chunk size from `monster_plan_chunk_size`; monsters themselves iterated on
  main thread (`weak_ptr_fast` refcounts non-atomic); requires
  `monster::compute_plan()` (BN moved move-planning into a worker-safe `build_plan` /
  `process_plan` split in `monmove`/`monster`).
- Map cache / vision: `parallel_for` over submaps for cache + visibility fill
  (`map.cpp:7234,9300`); `generate_lightmap_worker` per-z parallel (`map.cpp:9998`).
- Lightmap: `parallel_for` per submap-row `process_smx` (lightmap.cpp:761-767, 1566-1567);
  `atomic_colored_light_max` via `atomic_ref<uint32_t>` CAS (lightmap.cpp:396-414,
  with `__atomic` fallback for old toolchains — not needed at C++23).
- Shadowcasting: 16-octant xforms split via `parallel_for_chunked`
  (`shadowcasting.cpp:734-750`); `atomic_float_max` via `atomic_ref<float>` CAS
  (shadowcasting.cpp:89-104).
- Scent: `scent_map.cpp:265` gate (`parallel_enabled && parallel_scent_update`);
  parallel Y-pass then X-pass with an implicit barrier (313-349).

### 3.9 BOYD-relevant BN extras
- `world.cpp:478-575` `sqlite_map_db` (per-thread read connections, write mutex, WAL) —
  **out of scope**, BOYD has no SQLite.
- `mapgen_constructor` / `mapgen.cpp` `worker_safe` mapgen for lazy tiles — port trimmed
  (no Lua): builtin mapgen runs on workers; auto-note/sound/npc-spawn side effects are
  deferred or dropped on workers.
- BN tests relevant to porting: `tests/` has no dedicated thread_pool test in current
  BN (only `world_sqlite_test.cpp`, `cata_arena_test.cpp`); we should add a small
  `thread_pool_test.cpp` to BOYD (see §6 G).

---

## 4. BOYD current-state deltas (why this is a *port*, not a copy)

| Area | BN | BOYD |
|---|---|---|
| C++ standard | C++23 | **C++17** (CMakeLists.txt:270) |
| Thread pool / parallel_for | full | **absent** (`thread_pool.h` missing) |
| Worker RNG | present | absent (single global engine) |
| is_pool_worker_thread | everywhere | absent |
| Threading options | 6 options + LAZY_BORDER (≈2548-2626) | absent |
| DebugLog | mutex-guarded + worker prompts | old DDA style, no guards (verify) |
| Crash handler | re-init per worker | single main-thread init |
| overmapbuffer | shared_mutex + child mutexes + async | single global, **no locks** (overmapbuffer.h:200,756) |
| find_all | sync + async variants | sync only (h:408-414) |
| overmap_connection | mutex + cached_subtypes | plain vector cache, no lock (verify) |
| mapbuffer | submaps_mutex_ + pending_* + preload_omt | plain single-buffer, quad JSON (mapbuffer.cpp:233,365) |
| submap_load_manager | present | **absent** (net-new) |
| mapgen_async / deferred work | hooks + autonotes | **absent**; BOYD has no Lua → autonotes only |
| safe_reference | record-map registry + records_mutex + atomic next_id | **shared_ptr/weak_ptr-based** (safe_reference.h:23-72) |
| data_vars_cvt | shared_mutex LRU | **absent** |
| cata_arena | pending_deletion_mutex | **absent** |
| clzones deferred zones | deferred + mutex | present (verify lock absence) |
| monster planning | compute_plan + parallel_for_chunked | serial loop (do_turn.cpp:279-360) |
| lightmap / shadowcasting / scent / map cache | parallel, atomic reductions | fully serial |
| LOS / vision caches | mutex-guarded | unlocked |
| profile.h (Tracy) | present | **absent** → strip ZoneScoped or no-op |
| Save format | SQLite (V2) + parallel save | quad-file JSON `.omt`, no SQLite |

---

## 5. Adaptation points (custom work, NOT verbatim ports)

1. **Worker-safe world/mapbuffer read path.** BN's `preload_omt()` calls
   `world->read_map_omt(dim, omt, fn)` streaming per-omt JSON. BOYD instead reads quads
   via `mapbuffer::unserialize_submaps()` → `read_from_file_optional_json()` (BOYD mapbuffer.cpp:365-408).
   Plan: add a BOYD `mapbuffer::preload_omt(omt_addr)` that opens the quad file on the
   worker (BOYD's `read_from_file_optional_json` uses a fresh `std::ifstream` per call →
   already thread-safe for independent quad reads), deserializes the 4 submaps outside
   `submaps_mutex_`, and lowers them in under the lock, pushing duplicate-resident
   unique_ptrs to `pending_destroy_submaps_`.
2. **Compressed saves (zzip).** BOYD supports `has_compression_enabled()` (zzip replay,
   BOYD mapbuffer.cpp:256-266, 374-409). The `zzip` container is a single global file —
   **not thread-safe** for concurrent worker reads. Options: (a) gate lazy preload to
   compression-off worlds (recommended; simplest, document the tradeoff), or (b) add a
   read-`mutex` around zzip reads (serializes the decompress, still off the main thread).
   **Need user's answer**: do you play with compressed saves on or off?
3. **BOYD monster-turn refactor.** BN's parallelism requires extracting
   `monster::compute_plan()` (worker-safe, touches no non-atomic monster state) from
   `monmove::move()`. BOYD has no such split. Largest gameplay-risk edit; keep
   behavior-parity tests.
4. **BOYD has no Lua** — drop every `lua_lock` / `run_on_mapgen_postprocess_hooks` /
   deferred-mapgen-hook quantity; keep only auto-note deferral + worker guards for
   sound and auto_notes.
5. **No dimensions** — every `get_bound_dimension()`/`get_overmapbuffer(dim)` becomes the
   single global `overmap_buffer`/`MAPBUFFER`. `submap_load_manager` and mapbuffer APIs
   shrink accordingly (drop dimension fields).
6. **C++23 + style.** Ported code can use C++23 as-is (ranges/views, designated init,
   `<=>`, `std::latch`, `std::atomic_ref`). BN's repo enforces its own AGENTS.md style
   (`auto fn()->type`, `std::ranges::to`, etc.). BOYD's existing code is older DDA style.
   Use BOYD's house style for BOYD files; when porting whole BN files, keep BN's idioms
   but make them pass BOYD's build. `profile.h` (Tracy) doesn't exist in BOYD → drop
   `ZoneScopedN` or use a local no-op macro.
7. **Memory/eviction semantics.** `unload_omt(save=true)` + `pending_writes_` introduce an
   in-memory write-back cache that changes when border data is persisted. Since BOYD's
   save path is untouched, `pending_writes_` must be flushed by the existing save
   machinery. Verify interplay with `world::save()` and autosave.

---

## 6. Port plan (phases)

Dependency order. Each phase ends at a green build + runnable game; behavior must be
unchanged until the phase that introduces the feature says otherwise.

### Phase A — C++23 bump (**USER**, §1)
Blocking prerequisite for everything. No source edits beyond the standard change.

### Phase B — Core infrastructure (additive; zero behavior change)
- `src/thread_pool.{h,cpp}`: `cata_thread_pool`, `get_thread_pool()`, `submit`,
  `submit_returning`, `worker_loop`, `parallel_for`, `parallel_for_chunked`
  (`std::latch`), thread_local `is_pool_worker_thread()`, worker count
  `THREAD_POOL_WORKERS` (default `hardware_concurrency()-1`), serial fallback when 0/disabled.
- `src/rng.{h,cpp}`: thread_local worker engine + `rng_set_worker_seed()`.
- `src/cached_options.{h,cpp}` + `src/options.cpp`: the six options (prereqs, restart-
  required, group "performance" / a new "multithreading" subgroup), cached globals;
  defaults ON except 0-worker THREAD_POOL_WORKERS = off.
- `src/debug.{h,cpp}`: `DebugLogGuard`, `g_debug_log_mutex`, worker prompt queue +
  `drain_worker_thread_debugmsgs()`; keep main-thread `debugmsg` behavior identical.
- `src/crash.cpp`: `init_crash_handlers()` on worker startup.
- Bootstrap: `get_thread_pool()` at `main()`; optional `--check-mods` path unaffected.
- **Validate:** game plays identically; pool destructor joins cleanly at exit.

### Phase C — Shared-state thread safety (locks added; uncontended at first)
- `src/overmap_connection.{h,cpp}`: `mutable std::mutex` + cached-subtypes pattern.
- `src/line.cpp`: `distance_table_mutex`.
- `src/clzones.cpp`: deferred-zone mutex (port BN 1246-1272 if BOYD lacks it).
- `src/game.{h,cpp}`: `turn_los_blocker_cache_mutex_`; `src/map.{h,cpp}`:
  `skew_vision_cache_mutex` (heap-allocated `std::shared_mutex`).
- `src/auto_notes`/`src/map_extras.cpp`: defer `set_discovered()` when
  `is_pool_worker_thread()` (autonote-only mapgen_async).
- **Question for user (see §6 end):** keep BOYD's shared_ptr `safe_reference` as-is
  (it is atomic/thread-safe) — recommended — or port BN's record-map registry later as
  a performance pass. Correctness does not require the rewrite in BOYD.
- **Skipped:** no `data_vars_cvt`, no `cata_arena` in BOYD → those locks are moot.

### Phase D — Overmapbuffer concurrency
- `src/overmapbuffer.{h,cpp}`: `std::shared_mutex mutex` + `read_lock`/`write_lock`;
  double-checked `get()` (insert-before-populate); npc/extras/mapgen_args mutexes with
  documented order `mutex` → child; `get_or_init_mapgen_args()` `atomic_ref<char>` fast
  path. Adapt to single `overmap_buffer` global (drop dimension plumbing).
- Sync-only `find_all`/`find_random`/`find_closest` (skip BN's async search for now —
  revisitable later).

### Phase E — Mapbuffer concurrency + lazy-load pipeline (largest phase)
- `src/mapbuffer.{h,cpp}`: add `submaps_mutex_` (recursive), guard mutation paths +
  `lookup_submap_in_memory`; `pending_destroy_mutex_`/`pending_destroy_submaps_` +
  `drain_pending_submap_destroy()`; `pending_writes_mutex_`/`pending_writes_` +
  `unload_omt()`; **new** `preload_omt()` per adaptation §5.1/§5.2 (quad-file reads,
  zzip policy per user answer). Keep `save()`/`save_quad()` untouched.
- `src/submap_load_manager.{h,cpp}`: port (drop dimension; single buffer); two-step
  `update()` with parallel `preload_omt` dispatch → main-thread drain → lazy-border
  worker mapgen via `submit_returning` + `lazy_omt_futures_`; reap/drain hooks;
  `process_deferred_lazy_border_work()` wired to the render window;
  `drain_lazy_loads()` before world save/switch/shutdown.
- Wire into `game::do_turn()`/map update path (BOYD `do_turn.cpp` / `map.cpp` loaders).
- `src/sounds.cpp`: drop worker-raised sounds (port BN 1870-1880 guard).
- Gate behind `MULTITHREADING_ENABLED` (+ `LAZY_BORDER`); legacy synchronous load path
  remains as fallback when disabled. **Validate:** new game, load old save, move fast,
  watch memory + hitch reduction + no crashes over an extended session.

### Phase F — Per-turn compute parallelism (options ON by default)
- Monster planning: extract `compute_plan()` (worker-safe) →
  `parallel_for_chunked` over main-thread collected plannable list in
  `do_turn.cpp:279-360` (`game::monmove` equivalent), gated `PARALLEL_MONSTER_PLANNING`
	+ `MONSTER_PLAN_CHUNK_SIZE`.
- Map cache / vision: parallel fills (`PARALLEL_MAP_CACHE`); skew-visibility mutex used.
- Lightmap: `parallel_for` submap-row + `atomic_colored_light_max` atomic_ref CAS.
- Shadowcasting: octant split + `atomic_float_max` atomic_ref CAS.
- Scent: parallel Y/X passes (`PARALLEL_SCENT_UPDATE`).
- Validate per-feature with the serial toggle as the control.

### Phase G — Tests, verification, tuning
- New `tests/thread_pool_test.cpp` (parallel_for over a vector, submit_returning
  results, serial fallback path, worker RNG distinctness).
- `cata_test` suite under both `MULTITHREADING_ENABLED` on/off.
- Manual matrix: new game / load old save / dimension-switch worldgen / month-long
  playtest. Optional: build with AddressSanitizer (clang-cl preset) to shake races.
- Tune `THREAD_POOL_WORKERS`; document expected hitch reduction.

---

## 7. Risks / non-goals

- **Non-determinism:** parallel execution changes per-turn ordering (BN accepts this).
  Games are not replayed/replayed deterministically; saves are unaffected. Document.
- **Monster planning refactor** (§5.3) is the most behavior-risky piece; mitigate with
  the `PARALLEL_MONSTER_PLANNING` toggle set to *off-safe*.
- **zzip + lazy preload** conflict if compressed saves are on → needs §5.2 decision.
- **Edge races** in debug-window / SDL interactions: no SDL calls from workers (already
  the case for pool-only work).
- Non-goals: save/load speed, SQLite, dimensions, parallel save, game-loop Lua.

---

## 8. Open questions for user (needed before/while Phase E)

1. **Compressed saves:** is `has_compression_enabled()` (zzip) on for your worlds? Lazy
   preload needs a policy: (a) allow lazy only in uncompressed worlds (recommend), or
   (b) mutex-serialize zzip reads.
2. **safe_reference:** keep BOYD's shared_ptr implementation (correct + thread-safe,
   recommended) — confirm — or also pull BN's record-map registry later for perf parity.
3. **find_all async:** skip BN's async overmap search for now (recommend) or port it.
4. **Default ON:** confirm all six threading options default to ON (with
   `THREAD_POOL_WORKERS` default = cores-1).
5. **Phase order:** run Phase C/E before Phase F (locks before parallel) as written?