# BOYD Lua-first Platform v1

Status: accepted architecture specification for the sole BOYD Lua Platform.
Runtime behaviour is proved by `src/lua_platform_*` and test source, not by
this page.

## Purpose

Platform Lua is the native authoring model for BOYD core content and Mods. It
lets authors compose ordinary Lua functions, modules, native domain objects,
generation-safe handles, named tasks, and persistent state. Public operations
are shaped around game domains instead of parser keys.

## Authoring boundary

For author-facing content, Lua is the only executable content language. All
new behaviour, policies, conditions, effects, and workflows enter through the
Platform contract; EOC is not a second behaviour system. One isolated Lua
state per Mod separates ownership and ordinary Lua globals; it is not process
isolation, crash containment, a second runtime, or a second public API.

Static JSON may remain when it is passive, schema-validatable data. Such JSON
and Lua builders enter the same typed C++ content model; the distinction is
whether the source carries executable behaviour, not whether the source file
has a particular extension. The existing C++ JSON parser and EOC runner are
retained as private compatibility infrastructure for the C++ core and old
Mods while they still have consumers. No new Platform surface may depend on
them. The EOC runner is removable only after an inventory and reference audit
proves that EOC references have reached zero; retaining the parser for passive
or engine-owned JSON is not a failure of the Lua-first direction.

## One runtime and one public entry

Platform v1 is the only supported Lua runtime, loader, state model, and public
authoring contract. A Mod receives one package-local `boyd` table from:

```lua
local boyd = require("boyd")
```

The loader installs that table in `package.loaded["boyd"]` and provides a
Mod-local module resolver. Under the accepted trusted-code policy, ordinary
Lua/package and native module loading also remain available; these are module
mechanisms, not alternative game-authoring APIs. The public authoring surface is
the single `boyd` root. The Platform may own one Lua state per loaded Mod for
isolation; those states are all instances of this same Platform runtime and
share no alternate public contract.

For Cataclysm-BN compatibility only, the loader also installs a default-on
bridge of BN's `catalua` globals (`game`, `gapi`, `gdebug`, `coords`, and the
common enum tables).  These are thin adapters over the same public `boyd` API,
provided to ease porting.  They are not a second contract or a second authoring
entry, and new code should use `boyd` directly.

The authoritative public declaration is
`data/lua/types/boyd_platform_v1.d.lua`. The public root contains the following
stable groups:

- `boyd.content` — transactional native definitions and content builders;
- `boyd.runtime` — named handlers, lifecycle hooks, synchronous callbacks, and
  persistent task policies;
- `boyd.dialogue` — typed dialogue topics, responses, and extensions;
- `boyd.services` — generation-checked world, character, item, creature, NPC,
  vehicle, map, weather, mission, faction, time, and presentation services;
- `boyd.state`, `boyd.tasks`, and `boyd.presentation` — bounded persistent and
  author-facing runtime support.

## Mod discovery

A minimal Mod has one root-level `main.lua`:

```text
my_mod/
└── main.lua
```

An optional root-level `mod.lua` may return `boyd.ModDefinition { ... }` for
explicit metadata and dependencies. The directory name and `main.lua` are the
defaults. `content/`, `runtime/`, `lib/`, and `tests/` are author choices;
templates may recommend them but the loader never requires them. A Platform
Mod does not require a `lua/` directory, `manifest.json`, `modinfo.json`, or
JSON/EOC author files.

## Trust, libraries, and resource policy

Accepted on 2026-09-06: Platform Mods are trusted executable code chosen by the
player, regardless of author or source. BOYD does not promise to protect the
player's system from them. This is one Platform contract, not separate
restricted and unrestricted runtime tiers.

- Expose the complete bundled Lua standard library, including `io`, `os`,
  `debug`, and ordinary `load`, `loadfile`, `dofile`, and `package` facilities.
  Preserve `require("boyd")` as the stable game API and prefer local modules
  without making the Mod root a security boundary for other loading paths.
- Permit external Lua modules and native dynamic libraries where the host
  platform supports them. Native extensions are executable code with the game
  process's privileges; authors own OS, architecture, Lua ABI, and dependency
  compatibility. This does not create a stable ABI for internal C++ objects.
- Keep per-Mod Lua states for namespacing and ownership. A state is not a
  thread, a process sandbox, or protection against a native crash.
- Do not impose mandatory global Lua instruction or memory budgets by default.
  Profiling, diagnostics and explicitly enabled developer limits may assist
  debugging. Bounded queries, persistent data formats, valid parameters and
  handle/lifecycle checks in supported `boyd` services remain API correctness
  requirements, not a security boundary against trusted code.
- Present a clear execution-risk notice before first executing downloaded Mod
  code, including executable `mod.lua` metadata discovery. Selection to trust
  code is not a per-API permission dialog, and catalog inclusion is not a
  security guarantee. Record this as an integration requirement, not a claim
  that a launcher or game notice already exists.
- Report ordinary Lua errors with context and perform supported cleanup, but
  do not promise safe interruption of arbitrary loops/native calls, crash
  containment, or rollback of external filesystem/process side effects.

Integration acceptance evidence (tested build configuration and native runtime results) is maintained outside this document. The behavior below is the source contract; test source alone is not passing evidence. Interactive UI checks and native module packaging on each target platform require their own evidence.

Implementation checkpoint (2026-09-08): the loader source now opens the bundled
standard libraries, retains normal package searchers and native loading, and
inserts a Mod-local searcher before the ordinary searchers. Native search paths
also start with the Mod root's `?.so` (`?.dll` on Windows), preserving the original
cpath. Roots containing cpath metacharacters `;` or `?` use explicit
`package.loadlib` paths instead of an ambiguous automatic prefix. The reserved `boyd`
entry remains bound to the state-owned Platform table.
Native loading still depends on the host Lua build and module ABI. The Mod manager now presents a session execution-risk notice before discovering
Lua metadata (stderr for headless hosts); its startup UI ordering still requires
interactive acceptance. Direct loader embedders must provide their own notice.

Ordinary Lua 5.4 `require` returns the module and loader data on its first load.
If `mod.lua` forwards a module that returns a `boyd.ModDefinition`, use
`return (require("metadata"))` or assign its first return to a local variable;
metadata still requires exactly one typed return value. This does not change
`require("boyd")`, which always returns the reserved Platform root alone.

## Loading and lifecycle

The Platform lifecycle is a single transaction around the native engine:

1. discover root entries and parse optional native metadata;
2. resolve dependencies and create candidate Platform states;
3. run `main.lua` while static definitions are staged in `boyd.content`;
4. validate references, apply inheritance/patch operations, finalize native
   registries, and retain only a valid candidate;
5. commit the candidate atomically or roll it back in reverse registration
   order;
6. expose world-ready services and run named lifecycle/task policies;
7. retire states and invalidate their handles on shutdown or world replacement.

World and runtime generations are checked together with an opaque owner
identity. A handle copied within its owner remains a value, but it cannot be
used after owner retirement, runtime replacement, world replacement, or an
invalidated transaction. Raw C++ pointers, lifetime owners, and internal
generation counters are never part of the Lua contract.

Runtime code may be swapped only when the static content fingerprint is
unchanged. A changed content fingerprint requires a full data reload. Runtime
replacement preserves only the state explicitly defined by Platform lifecycle
and persistence rules; external filesystem or process side effects are trusted
code responsibilities and are not silently rolled back.

An author-tool entry under **Debug menu → Game → Reload Lua Mod scripts**
also appears in the searchable debug action list. It calls the existing runtime
swap operation for active Mods, preserves its static-content gate, and displays
loader failures. Reload is rejected while an active Mod still has an executing
Lua call stack. A successful swap does not imply callbacks succeeded; inspect
the message log. Interactive UI acceptance remains separate from native backend
tests. Restart the game when static definitions change.

The **Debug menu → Console → Lua** tab executes an explicitly submitted
text chunk in a selected, already loaded Mod's state. Use `require("boyd")` as
usual and `return` to display values. Execution is deferred until outside the
ImGui drawing frame; it neither creates another runtime nor automatically runs
saved input. Console changes are immediate and are not rolled back on error.
The explicit call enters the selected owner's callback scope; normal world-ready,
handle-generation and domain checks still apply to services.
Return display shows at most 16 values and 1024 source bytes per string, escaping
control bytes and replacing invalid UTF-8. Returned tables show up to 20 raw
fields in unspecified order; nested tables and other objects appear as type
labels. No `__pairs` or `__tostring` runs. Return a nested field explicitly to
inspect it. These are display limits, not script quotas.
Recursive execution in the same state and execution during a script reload are
rejected. Interactive console acceptance remains separate from native backend tests.

Item fingerprints include patch-field presence: omitting a field inherits its
source value, while explicitly supplying a default value overwrites it.

## Native content model

`boyd.content` is a pure-Lua native typed builder and registrar surface, not a
JSON key mirror or raw JSON pass-through. Domain-specific typed option tables
are valid inputs when the corresponding builder declares and validates them;
they are not generic legacy objects for a later loader. A domain builder has a
stable id, bounded scalar inputs, typed references, and explicit transaction
ownership. The registrar design supports the following operations where the
domain requires them:

- add a new definition;
- replace or extend an earlier definition with clear ownership;
- delete only an entry owned by the current transaction;
- resolve references in deterministic dependency order;
- finalize caches and derived relationships once;
- undo every mutation in reverse order on candidate failure.

`boyd.content.extend_item_group(definition)` accepts a newly built `ItemGroup`
as an entry-only patch to an existing group of the same collection/distribution
kind. It preserves native entries and contributions from earlier Mods, keeps
the target's ammo/magazine defaults unchanged, and fingerprints the extension.
Candidate rollback restores the previous entry boundary. `edit_item_group`
instead clones a definition staged earlier by the same Mod; it is not a way
to extend a native group or another Mod's group.

Complex registrar work is still an implementation milestone. Until a domain's
source, declaration, migration shape, test source, and documentation are
closed, its ledger disposition remains unverified or bounded. Unsupported
inheritance, dynamic references, implicit defaults, or side effects become
classified migration TODOs rather than hidden parser calls. A registrar may
share the typed C++ storage and finalization pipeline with passive JSON, but
that implementation reuse never changes the Lua authoring contract into a JSON
loader.

## Domain services

The current Platform surface is organized by native responsibility rather than
legacy selector names. Important service families include:

- identity and snapshots for characters, creatures, NPCs, items, vehicles,
  missions, zones, and world locations;
- bounded inventory, equipment, item-use, crafting, recipes, requirements,
  mutations, bionics, skills, proficiencies, martial arts, effects, and needs;
- map, overmap, weather, time, factions, camps, hordes, gates, mapgen, and
  world information;
- dialogue, activities, interactions, hooks, named tasks, messages, and
  presentation callbacks.

Each service documents read/write phase, bounds, return envelope, lifetime
guards, and failure behavior. Read operations require a readable active
Platform context. Mutations require the correct transaction or runtime phase.
Callbacks receive typed payloads and handles, not arbitrary engine objects.

`services.mutations.remove_type(character, type)` removes every mutation whose
native `types` contains the requested string, using `unset_mutation` semantics
(no purifier downgrade or prerequisite restoration). The explicit Character
handle may target an avatar or NPC; runtime write and handle lifetime guards
apply. The type must be nonempty, NUL-free and at most 256 bytes. An unknown type
is a successful no-op. The result contains `type`, a detached `removed` array of
`GameId<mutation>`, and `removed_count`; array ordering is unspecified.
Migration lowers literal `u_lose_mutation_type` / `npc_lose_mutation_type` only
when the corresponding actor is proven. Dynamic legacy variables, additional
options and ambiguous actors remain explicit manual-rewrite TODOs; ordinary
Lua can compute the string before calling this service.

Purifiability conditions query `services.mutations.is_purifiable(character, id)`
and unwrap its result envelope. Reading the static definition would ignore
Character-specific intrinsic overrides. This migration covers literal ids and
proven actors; unsupported shapes remain TODOs. These bounded implementations
are not claims of full EOC semantic acceptance.

The migrator does not automatically lower legacy `add_trait`, `lose_trait`,
`activate_trait` or `deactivate_trait` effects (either actor) to `grant`, `remove`
or `set_active`. Adding a legacy trait clears other mutations sharing its types;
`grant` preserves them and emits an event. Removal differs in base-trait
bookkeeping and event policy. Repeated native activation/deactivation may consume
resources, transform a mutation or invoke callbacks, whereas `set_active` skips
an already-satisfied state. These inputs produce a located `semantic_choice`
TODO, including in false branches. Authors choose the intended ordinary Lua
composition; the public services retain their existing domain contracts. Their
ledger entries are primitive availability, not automatic migration equivalence.

Mapgen callbacks may stage bounded static NPC and global zone requests with
`ScriptMapgenContext:queue_npc` and `queue_zone` (128 of each per callback).
They validate IDs and current-OMT coordinates without spawning external objects.
Failed callbacks discard the requests. After the map transaction commits, native
publication installs zones first, then NPCs with native unique-ID deduplication.
Publication is a post-commit phase, not part of submap rollback; native publication
errors are logged and do not turn a committed primary map into a fallback map.
Immediate `place_npc`, `place_zone`, vehicle and other external mutations remain
unavailable inside the callback. Ordinary runtime service writes remain blocked.
`ScriptMapgenContext:set_item_faction` is a map-only ownership operation: it
updates ground stacks and their contents inside the current OMT and participates
in submap rollback. It does not assign vehicle or vehicle-cargo ownership.

`boyd.presentation.canvas` runs a bounded frame callback in the native ImGui
window system, using registered tileset sprites rather than a second UI runtime.
It requires a ready world and an active runtime callback; no renderer means
`false` without invoking Lua drawing or charging for an interaction. Logical
canvas dimensions are 1..2048 pixels, scaled together to fit the display. Each
frame permits 4096 primitives and its context is invalidated on return, including
errors. Canvases cannot nest. They use real time without advancing game turns.
`allow_quit=false` requires the Mod to provide its own close control. Callback
failures close the window and propagate to the caller. Optional canvas music and
`boyd.presentation.play_sound` reuse native audio with canonical asset paths
confined to the owning Mod; temporary music is restored when the canvas exits.

Native barter UI and service payments are available through
`boyd.services.trade.open(npc, buyer, cost, title)` and `pay(npc, buyer, cost)`.
They require explicit live parties and reject any buyer other than the active
avatar; no removed dialogue-context purchase helpers or implicit avatar aliases
are restored. `order_price(npc, buyer, item_id, count)` is a read-only quote for
made-to-order goods using `npc_trading::trading_price_for_order`. Lua must
revalidate the price before payment and explicitly handle inventory delivery.
This is not a reservation of existing Items; existing-stock transfers continue
to use the exact-Item `quote/get/commit` API.

## Persistence, tasks, and failure semantics

- Persist explicit serializable state and stable entity identities, not live
  handles, functions, C++ pointers, or arbitrary Lua globals. Exact scopes,
  accepted value types and payload bounds are defined in LuaLS and native code.
- Persistent tasks refer to named handlers and versioned payloads. On reload,
  resolve identities into fresh handles; unavailable entities, missing handlers
  and payload migrations follow the documented retry/failure policy.
- Native service results, optional values, errors, snapshots and cursors follow
  each declared signature. A detached snapshot is not a writable engine object;
  tokens/cursors can expire and must not be reused after their stated lifetime.
- Content registration rollback is not a universal gameplay transaction.
  Multi-step world operations are atomic only where the API explicitly promises
  it. Files, processes and native extension side effects remain author-owned.

The serializer enforces the existing encoded-size limits while
staging JSON, rather than first constructing an arbitrarily larger buffer. The
state codec retains its 1 MiB limit and runtime scope files retain 16 MiB. Failed
serialization does not begin writing to the destination. Value/key limits and
file formats are unchanged.

Lua save output also overrides the generic JSON writer's fixed decimal
precision on these private staging streams. Finite state and payload doubles use
round-trip precision, preserving small fractions and large magnitudes without
changing other game JSON writers. Old files remain readable, but precision lost
in earlier saves cannot be recovered.

Task query results (`tasks.get`, `tasks.next`, and `tasks.list`) are detached
snapshots. The lifetime fix copies selected native records before allocating
Lua result tables, so cancellation during a Lua allocation cannot invalidate the
records being returned. Native regression source models cancellation at that
boundary.

The same task-lifetime fix keeps the existing migration mutation guard active
while constructing metadata, invoking the callback, decoding its result and
committing the candidate. It restores the previous flag on success or failure;
this does not introduce a sandbox or roll back unrelated callback side effects.

Task-counter persistence stores each Mod's `last_task_id` in both
state scopes, including records with no pending tasks. Loading takes the maximum
counter across loaded scopes and pending records; exhausted signed task-ID space
remains exhausted. Absent-Mod records retain the counter when resaved. Older
version-1 records without this optional field still load using their pending task
IDs; IDs already discarded before that legacy save cannot be reconstructed.

The due-task cancellation fix keeps selected tasks visible to queries and
cancellable until their individual dispatch starts. A preceding callback can
cancel a later task due in the same processing pass. Selection still snapshots
the pass and uses due-turn/ID ordering: newly scheduled tasks wait for a later
processing pass.

The read-only `boyd.state.world.keys(after_key?, limit?)` and character-scope
equivalent expose copied keys for the owning Mod after `world_ready`. Pages use
bytewise lexicographic order, an exclusive string cursor and a default limit of
20 (1..200). They include total/matched/returned counts and `next_after` only when
another page exists. Values remain behind `get`; modifying the returned table
does not mutate state. Each call takes a fresh snapshot, so restart pagination
if keys change between calls.

## Behaviour instead of EOC

Lua expresses conditions, effects, branching, loops, composition, and policy
with ordinary code over Platform services. A native service can expose a
bounded operation such as a snapshot query or a typed mutation; it must not
recreate an EOC key tree, a JSON loader, or an opaque runner.

The active capability workflow is
`data/lua/LUA_FIRST_EOC_WORKFLOW.md`. Work is grouped into coherent domain
capability batches, not a promise to migrate the whole inventory. A bounded
disposition means named real shapes work; it does not mean the selector,
domain, or corpus is complete. A primitive disposition means native building
blocks exist; it is not migration parity. Only the final semantic gate may
promote a disposition to verified.

The legacy C++ JSON parser and EOC runner remain private compatibility paths for
core and old-Mod definitions during the transition. Platform definitions do
not call them. When the last EOC reference is gone, the runner can be deleted;
that deletion is a separate retirement gate and does not require deleting all
passive, schema-validated JSON.

## Migration TODO taxonomy

Every migration TODO carries one primary category and a source location:

- `auto_fix` — the required Platform API already exists, but the migrator does
  not generate the correct Lua shape yet; fix the migrator/output rather than
  adding a new core capability;
- `manual_rewrite` — an author or maintainer must express the workflow in
  ordinary Lua because there is no safe mechanical translation;
- `platform_gap` — the required typed native service, registrar, or lifecycle
  boundary does not exist yet; only this category drives Platform core work;
- `semantic_choice` — the old shape permits more than one intentional native
  interpretation and a human must choose the desired behaviour.

TODOs are boundary records, not completion records or a progress score. A
smaller TODO count can hide a lossy rewrite, while a larger count can be honest
evidence of bounded coverage. Platform closure is judged by the source,
declaration, tests, documentation, and safety boundary of each capability
batch; no milestone requires TODOs to reach zero.

## Tools and evidence

The source of current Platform references is deliberately small:

- `data/lua/types/boyd_platform_v1.d.lua` — LuaLS contract;
- `src/lua_platform_*.cpp` and `.h` — native registrations and lifecycle;
- `data/lua/reference/boyd_platform_*.schema.json` — explicit schemas;
- `tools/lua_api/generate_platform_native_inventory.py` and its checker;
- `tools/lua_api/generate_platform_contract.py` and its checker;
- `tools/lua_api/generate_platform_coverage.py` and its checker.

JSON/EOC migration tooling, replacement ledgers, and the platform semantic test
sources are not part of the BOYD port and are intentionally absent.

Generated references are outputs, never hand-edited evidence. Refresh them only
when their declared inputs change. Validation cadence, current priorities, and
completion reporting are defined once in
[the EOC capability workflow](LUA_FIRST_EOC_WORKFLOW.md).

Optional standard helpers, internationalization and author tools remain
separate needs. Proposed `boyd.std` helper names are not frozen public contracts;
any future implementation uses the sole `require("boyd")` entrypoint.

### Runtime text internationalization

The independent draft exposes `boyd.services.translate(text, context?)` and
`boyd.services.translate_plural(singular, plural, count, context?)` after
`world_ready`. Both return strings using the current native catalog. Literal
calls can be extracted by `tools/lua_api/extract_translations.py`; its README
contains the author example and catalog limitations. This is source-level work,
not completed native acceptance. Metadata translations, content builders beyond
Item/Skill/SkillDisplay, and live catalog reload remain outside this slice.

For Item names/descriptions, the draft also accepts immutable `LocalizedText`
values from `boyd.content.text(text, context?)` and
`boyd.content.plural_text(singular, plural, context?)`. These retain source text
for native deferred translation; ordinary strings keep their untranslated
behavior. Item descriptions reject plural values. A singular marked name uses
the same source for plural fallback; use `plural_text` to supply a distinct
plural. Source forms must be nonempty and all inputs must exclude NUL. Inherited
fields retain the parent's translation object; explicit strings replace it.
Context, plural form and literal/translated status enter the static fingerprint.

The same `content.text` marker now also covers Skill names/descriptions,
SkillDisplay labels, and theory/practice level descriptions. All of these fields
are singular-only and reject `content.plural_text`. Plain strings remain literal;
omitting a practice description still leaves the independent practice map alone.
Translation context participates in static fingerprints. Native source tests cover
fallback display, invalid plural input, atomic method failure and rollback;
locale/catalog execution remains unverified.

## Templates, examples, and maintenance

`data/lua/templates/minimal/` and `complete/` are authoring scaffolds. The
bundled `data/mods/Lua_Example_Mod/` is a runnable root-`main.lua` example;
it demonstrates a vertical slice, not whole-platform completion. Templates
may suggest `content/`, `runtime/`, and local modules but must not turn those
suggestions into loader requirements.

Changes to discovery, lifecycle, native registrations, declarations, or schema
update this specification and the affected documentation. Source and tests
remain authoritative; prose never promotes a planned capability into a shipped
one.

### Explicit empty scalar values

`boyd.services.types.null` is an immutable `NullValue`: it retains a key in a
Lua context, scalar callback/task payload, or persistent state. `nil` retains
its ordinary Lua deletion semantics. `tostring(null)` is the empty string;
compare against the explicit value rather than using Lua truthiness. Variable
snapshots expose a present empty value as `exists=true, value=nil`, so a
missing-value fallback applies only when `exists=false`. Native dialogue `get`
returns `NullValue` for a stored empty value and `nil` for an absent key.
Typed save entries encode it as `type="null", value=null`; existing scalar
entries keep their encoding. Context-to-native math conversion retains it as
an empty native value. Native regression execution for this addition is pending
batch acceptance; it does not promote EOC selectors to verified by itself.

### Variable reads with two participants

`services.variables.resolve(context, actor, scope, key, participants)` accepts an
optional `{ alpha = handle, beta = handle }` table. When supplied, actor-scoped
reads select that participant, including the final target of indirect references.
An absent participant reports a missing value and does not fall back to `actor`.
Calls without the table retain their explicit-owner behavior. This extension has
source and regression coverage; native execution remains part of batch acceptance.

`services.variables.set_resolved(context, actor, scope, key, value, participants)`
uses the same optional participant selection for writes. Missing participants return
`missing_actor` without writing through the fallback actor. Context nil deletion
and explicit `services.types.null` storage keep their existing behavior.

Variable snapshots represent empty elements inside native arrays with
`services.types.null`, preserving leading, trailing, and nested array slots.
A top-level empty variable still uses `exists = true, value = nil`.

Variable writes accept dense arrays recursively, including `services.types.null`
slots. Array conversion uses the same depth and node bounds as snapshot reads;
sparse arrays, named keys, cycles, and unsupported elements fail before native
mutation. This enables native variable-array round trips. Task payloads and persistent
state also support owned dense arrays as described below.

### Persistent dense arrays

Task payload fields and state values accept dense arrays of scalars, explicit
`services.types.null`, and nested arrays. Conversion copies every element into
immutable owned storage; reads produce fresh Lua tables. Type-tagged array
entries preserve integers, floats, strings, booleans, and empty elements across
save/load. Existing scalar encodings are unchanged. Each value allows at most
512 nodes and 8 nesting levels, within the existing string and total storage
limits. Sparse tables, named keys inside arrays, cycles, nonfinite numbers,
functions, and live handles fail before the state or task is changed.
Source and regression tests are present; native acceptance remains pending.

Persistent values also accept absolute map-square `TripointCoord` values, including
inside arrays. They save three integer components under `tripoint_abs_ms` and
restore a typed coordinate, without retaining any map pointer. Other coordinate
spaces remain rejected at this persistence boundary.

Mutation `set_active(character, mutation, active, retrigger)` remains idempotent
by default. Passing `retrigger = true` explicitly invokes activation or
deactivation even when the requested state is already satisfied, allowing repeated
resource costs, charge progression, and native callbacks. Existing permanent-trait
and activatable-trait requirements still apply. Native parity for other mutation
shapes remains unverified.

`services.mutations.invoke_activation(character, mutation, active)` executes the
native activation/deactivation action directly, including repeated costs,
transformations, and callbacks. Unlike setting a permanent mutation's state,
this action also permits cached or absent traits and does not require the
`activated` definition flag. It validates the mutation id and exact Character
handle, and returns the resulting permanent-presence and active flags.

`services.mutations.erase(character, mutation)` invokes native mutation clearing,
retaining base-trait bookkeeping and emitting no additional loss event. It accepts
an already-absent mutation. `remove` continues to perform its documented base-trait
and event synchronization. Both operations retain native cache and hook behavior.

`services.mutations.replace(character, mutation, variant)` clears other mutations
sharing any mutation type before invoking native set semantics. It preserves
base-trait bookkeeping, adds no gain/loss events, and permits repeated assignment.
Native hooks and variant fallback remain active. `grant` retains its distinct
non-conflicting grant and gain-event behavior.

Mutation definition enumeration accepts `services.mutations.definitions({order = "native"})`
to retain the loaded registry order, including across pages. The default `order = "id"`
continues to sort identifiers. Migrated trait iteration requests native order so that
random draws and the final iteration variable follow the source traversal. This option
and its native regression source still require the batch native acceptance gate.

Vitamin definition enumeration supports the same `order = "id" | "native"` option
through `services.vitamins.definitions`. Native order is retained after query
filtering and before pagination; the default remains ID order. Migrated vitamin
iteration requests native order. Its C++ regression source covers both ordering
modes and filtered pages; native execution remains part of batch acceptance.

`services.registry.list` and `services.registry.definitions.list` also accept
`order = "native"`; omitted or `"id"` keeps identifier sorting. Each order has a
separate catalog cache, invalidated together on language changes. Native order
means the registry's enumeration order, not a stable order across different data
loads. Filtering retains that order and pagination is applied afterward. Migrated
body-part and JSON-flag traversal requests it. Native test execution is still due.

`services.hordes.monsters(group, recursive, {order = "native"})` preserves the
native group traversal sequence, including repeated monster occurrences. Default
`order = "id"` keeps the sorted, unique list. Pagination in native mode counts
occurrences, and migrated monster-group iteration requests this mode. Native
comparison test source is present; execution remains due at batch acceptance.

`services.items.possible_from_group(group, {order = "native"})` preserves
the native item-group pointer-set traversal order. The default remains sorted
unique item IDs. Native order is meaningful within the current process and data
load, not a stable ordering across launches. Migrated item-group iteration uses
this option. Native comparison test source is present; execution remains due.

Migrated nested `foreach` loops snapshot their inputs separately and share
the dialogue variable store. An inner loop does not restore the outer iterator
value on return; the next outer iteration overwrites it normally. Unsupported
nested effects still leave a migration gap. Generated Lua execution covers this
ordering; native comparison execution remains due.

Migrated `foreach` arrays also accept the string `game_option` mutator.
Its option name resolves dialogue participants independently, and all option
values are read before the first iterator write or body effect. Missing or
non-string options fail explicitly. Generated Lua tests cover both participants,
snapshot timing and failure before body execution; native execution is pending.

Dynamic `foreach` strings can read monster default factions and translated
martial-art technique names or flavor descriptions through typed definition
services. Their identifiers may recursively use supported string expressions;
participant variables retain their own alpha/beta ownership. Generated Lua
execution checks nested option lookup and full-array evaluation before effects.
Native comparison execution and the remaining string mutators are still due.

Migrated `foreach` strings support `valid_technique` through
`characters.choose_technique`, selecting for alpha against beta before body
execution. Dynamic blacklist strings retain participant ownership. Blacklists
have no additional entry-count cap; required character provenance and ID
validation remain explicit migration limits. Generated Lua tests cover flags,
300-entry lists and selection timing. A same-seed native comparison test is
provided but has not run; this is not evidence of full native selector parity.

Explicit `{str = ..., i18n = true}` string expressions in migrated
`foreach` arrays use `services.translate`, including nested supported mutator
arguments. Plain string literals remain untranslated. Translation runs while
building the input snapshot, before body effects. Generated Lua execution covers
this order; native localization comparison is still pending.

`activities.revert_npc_job` always performs native NPC state restoration,
including idle NPCs with pending backlog or saved mission/attitude state.
Migrated `revert_activity` calls this operation instead of cancellation.
The result reports `restored = true`; the legacy `changed` field only records
whether a job was active beforehand. Generated Lua routing/error tests pass;
the idle-NPC native comparison test still awaits execution.

NPC work migration uses `activities.assign_npc_job` for butchery, planks,
trees, construction, farming, fishing, mining, mopping, repeated reading,
study, loot sorting, disassembly, and vehicle deconstruction/repair. These
operations assign the native activity actors instead of approximating work
with a fixed duration. Generated Lua tests verify all fourteen routes and
failure propagation. Native assignment comparison test source is present but
has not executed; other interactive NPC job paths still require review.

Migrated NPC reading, ebook reading and crafting use the corresponding
`assign_npc_job` operations and native selection flows. A returned
`assignment_rejected` leaves execution free to continue, matching native
return-without-assignment behavior; other service errors propagate. Generated
Lua tests cover success, no assignment and stale-handle failure. Interactive
selection and gameplay acceptance remain pending.

The `find_mount` NPC job follows native creature traversal and assigns the
selected mount. When none is available, it restores an active player-directed
NPC job before returning `no_match`; idle NPCs remain unchanged. Migrated
`find_mount` treats that result as a normal return and propagates other errors.
Generated Lua branch tests pass; native active/idle no-match comparison source
is present but has not executed. Successful mount selection still needs runtime
acceptance.

Migrated `morale_chat_activity` uses the native socialize actor for the
avatar and the exact NPC partner for ten minutes. `drop_items_in_place` uses
the native `drop_carried_items` order, retaining its inventory filtering and
empty-inventory behavior. Generated Lua tests verify event and overridden NPC
participants; native activity execution and inventory outcomes remain unverified.

Migrated `start_training` calls `npcs.training.start_selected` with the
exact NPC provider and avatar student. It retains the native selected course,
payment and duration calculation instead of assigning a fixed training timer.
A successful call that starts no training remains a normal return. Generated
Lua routing/error tests pass; native course/payment execution remains pending.

`npcs.training.start_selected(provider, avatar, "seminar")` opens native
seminar participant selection, retaining follower eligibility and cancellation.
The avatar handle is validated before selection; returned provider/player flags
do not enumerate all seminar students. Migrated `start_training_seminar` uses
this mode. Generated Lua cancellation/routing tests pass; native menu, payment
and multi-student training acceptance remain pending.

Selected training also supports `"npc"` mode: the avatar teaches the exact
NPC using that NPC's selected dialogue course. The avatar argument remains
explicit and validated even though its role changes to teacher. Migrated
`start_training_npc` uses this mode when its NPC is proven. Generated Lua
role/routing tests pass; native skill transfer, fees and activity completion
remain pending acceptance.

Grooming effect migration invokes native style selection for hair/beard and
native haircut/shave services with the exact NPC and avatar client. These
effects are no longer silently discarded. Without a proven NPC they remain
explicit migration gaps. Generated Lua tests cover all four calls and missing
provider handling; native appearance and morale outcomes await acceptance.

`trade.open` optionally resolves the seller's native intercom trade delegate;
default calls retain the explicit seller. Migrated `start_trade` enables
delegation, uses the active avatar, zero initial cost and a translated title.
Cancellation is a normal return. Generated Lua tests cover that contract;
native buyer-validation test source is present but unexecuted, and delegated
barter UI acceptance remains pending.

NPC wake, dismount, temporary-rule reset and lead-to-safety effects migrate
to native NPC orders. This preserves wake effects/rules and native dismount
and destination behavior instead of skipping the command or only changing
attitude. Generated Lua routing tests pass; wake/rule-reset native comparison
test source is present but unexecuted. Mounted and pathfinding outcomes still
require native acceptance.

Migrated NPC conversation ending calls `npcs.dialogue.finish`, preserving
the native first-topic change to `TALK_DONE` without exiting the Lua callback.
Stat reveal and combat-style selection open their native NPC interfaces.
Generated Lua tests cover the three operations in sequence; native topic-state
comparison source is present but unexecuted, and the two menus await interactive
acceptance. Missing NPC provenance remains a migration gap.

Combat-insult migration invokes `npcs.dialogue.provoke_combat`, preserving
the native topic change and hostility together. Generated Lua tests verify
event/override NPC routing; native topic/attitude comparison source is present
but unexecuted. This does not establish combat gameplay acceptance.

Follower migration uses `join_player`, `stop_temporary_following` and
`make_neutral` instead of attitude-only writes. This retains follower/faction
setup and cash transfer, the allied-NPC stop guard and stranger-topic reset.
Generated Lua routing tests pass; allied/non-allied state comparison source
is present but unexecuted. Join-state runtime evidence remains outstanding. Stop/neutral operations
now call native talk functions so their notification rules are retained; message
comparison test source is present but has not executed.

Migrated `leave` uses `leave_player` to remove follower membership, create
the independent faction and reset work priorities/topic. Native leave notification
and direct mission reset are preserved, including the previous-mission value.
`follow_only` uses `follow_temporarily` to clear guard and long-term goals
without transferring cash or joining the player faction. Generated Lua routing
tests pass; temporary-follow native comparison source is unexecuted and full
leave/faction runtime acceptance remains pending.

Confrontation migration routes `hostile`, `flee`, `player_leaving`,
`start_mugging` and `remove_stolen_status` through their existing NPC services.
This preserves hostile-event dispatch and its already-hostile guard, visibility-based
hostility notification, flee/mugging messages, departure patience and stolen-item
claim clearing. Generated Lua exercises participant overrides and error propagation;
native message/patience comparison source is present but unexecuted. Hostile event,
visibility and stolen-item lifecycle runtime acceptance remain pending.

Guard assignment/removal migration uses `set_guarding` and its native talk functions,
rather than attitude-only changes. This retains the allied/non-allied branches,
activity restoration, guard destinations and topics, and the allied stop notification.
Generated Lua participant/error tests pass; allied/non-allied stop-state comparison
source remains unexecuted, and assignment/camp/activity runtime coverage is pending.

Gratitude migration checks the `make_thankful` result and retains the resolved NPC
participant. Generated Lua covers routing and failure propagation; native comparison
source covers hostile/non-hostile attitudes, friend-topic retention and personality
bounds, but has not been compiled or executed.

Medical-aid migration uses `npcs.medical.provide_aid` for all four native aid effects:
basic/advanced treatment with or without nearby walking allies. The existing service
calls the native talk functions, including healing, relevant wound removal, patient
waiting activity and provider busy duration. Unproven NPC providers remain explicit
migration gaps. Generated Lua tests cover all four level/allies combinations, avatar
patient identity, provider overrides and failure propagation. Random healing, ally
range filtering and activity/effect duration runtime acceptance remain pending.

Control transfer and its menu are no longer classified as successfully migrated
no-ops. Their migration still needs participant continuity across handle invalidation
and, for direct transfer, original dialogue branching. Bare-string `clear_dimension`
and `place_override` are also explicit gaps: their native registrations require
object parameters. This does not affect the existing object-form world renderers.

Control-service rejection test source checks non-allied targets and wrong avatar
participants, including identity/faction/attitude retention and no handle invalidation.
This source has not run and does not establish successful transfer, menu cancellation,
or post-transfer callback continuity. The menu implementation already invalidates
handles only when the native avatar identity changes.

Avatar handles now capture the native character ID and reject an in-place identity
change with `stale_avatar_identity`, even before the enclosing control service
invalidates the runtime handles. Fresh handles use the new character ID. This closes
the stale-avatar window during native control-transfer hooks without changing their
ordering. A focused in-place identity regression is present as unexecuted test source;
full control-transfer and hook runtime acceptance remain pending.

Animal-purchase migration keeps center-first nearby placement and passes
`upgrade=false` to `spawns.monster` (omitted upgrade retains the existing true default).
Successful chicken/horse/cow placement sets friendliness to -1 and the permanent pet
effect. Blocked placement continues; other errors propagate. These native effects do
not charge payment themselves. Generated Lua tests cover species, participant overrides,
pet setup and blocked/error continuation. Native placement/upgrade/pet runtime acceptance
and the original blocked-placement debug notification remain outstanding.
A fixed-seed native comparison source now covers chicken/horse/cow position, type,
friendliness and permanent pet duration; it has not been compiled or executed.

Spawn-upgrade regression source additionally uses an upgrade-capable test monster
with evolution enabled, covering omitted/true/false arguments and uninitialized
upgrade time for the disabled path. It remains unexecuted; ordinary pet species
alone are not evidence that the upgrade option works.

Refusal migration uses `npcs.record_refusal` for follow, lead, equipment, training
and personal-info requests, checking failures and retaining the resolved participant.
The native cooldown durations are unchanged. Generated Lua verifies all request routes
and failure propagation; repeated-request duration/permanence comparison exists as
unexecuted C++ test source.

NPC class/faction/first-topic migration resolves supported string expressions at each
operation through the participant-aware string renderer, then checks the service result.
The earlier class/faction branch that rejected dynamic values has been consolidated.
Generated Lua tests mutate a context variable between operations to verify live lookup,
participant overrides and failure propagation. Full native parameter/participant
coverage remains unverified; unsupported expressions retain explicit migration gaps.

NPC radio-representative migration now calls `set_radio_representative` with the
resolved NPC and current avatar owner, matching the native global-owner choice.
Generated Lua checks participant overrides, owner identity and failure propagation.
Unexecuted native test source checks representative marking, repeated registration
and retention of other representatives. Full native dialogue/owner acceptance is pending.

`npcs.request_talk` retains the native wants-to-talk notification: only on an actual
attitude transition and only when the NPC sees the avatar. NPC wants-to-talk migration
uses this service and checks its result. Generated routing/error tests pass; repeated
request silence has unexecuted C++ coverage, and visible/hidden native comparison
remains pending. Generic attitude writes keep their existing behavior.

Explicit callback wants-to-talk migration distinguishes alpha (`u_`) and beta (`npc_`).
Either participant may be an NPC; non-NPC participants are skipped as in native
`get_npc()` handling. Generated Lua covers two NPCs, avatar alpha, and two non-NPC
participants. This routing evidence does not replace native visibility acceptance.

Explicit callback `u_make_radio_representative` now registers an NPC alpha with the
current avatar owner; it does not substitute beta or use alpha as the owner.
Generated Lua verifies independent alpha/beta registrations. Non-NPC misuse is
skipped; parity with the original null-NPC debug diagnostic remains outstanding.
This diagnostic boundary and native runtime evidence prevent full semantic acceptance.

`trade.selling_offers(npc)` returns native `init_selling` entries in their original
order, with exact Item handles and native price/count/charges. It neither reserves nor
transfers items and does not replace the exact-item quote/commit transaction. Prices
are native NPC offer valuations, not guaranteed settlement prices. A native comparison
source is present but unexecuted. Allowance-gift selection and settlement remain pending.
