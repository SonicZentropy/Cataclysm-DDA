# Lua-first EOC capability workflow

Status: active workflow for the sole `require("boyd")` / Platform v1 system.

## Objective

Work on one complete author workflow at a time, in this order:

1. Fix runtime blockers that prevent loading, playing, saving, or reloading.
2. Close and verify composable native domain capabilities needed to replace EOC.
3. Migrate shipped behaviour after capability acceptance; remove the EOC runner
   only when an exact reference audit proves its references are zero.

Lua is the sole executable authoring language. Passive schema-validatable JSON
may remain. Do not add public JSON loaders, EOC runners, legacy key trees, or
hidden compatibility calls; the transitional EOC path stays private.

Optional helpers, internationalization, and author tooling enter a batch when an
actual workflow needs them; they are not prerequisites for every Lua change.

The accepted trust/library/resource policy is defined in
`LUA_FIRST_PLATFORM.md`. Reliability work means correct errors, lifecycle and
native API semantics; it does not restore a security sandbox or mandatory
runtime quotas. Track full-library/module-loader implementation separately from
accepting that policy.

## One domain batch

A batch records its author-visible result, affected files, unresolved boundary,
and acceptance evidence in one compact checkpoint. Include native implementation,
LuaLS declarations, relevant regression tests, and migration output when affected.
Use ordinary Lua functions and typed domain services, not selector-shaped APIs.
Do not create another progress tracker or update generated counts after each edit.

## Validation

Select the checks that match the changed inputs; not every listed command is
required for every Lua task.

| Change | Batch acceptance |
| --- | --- |
| Lua contract or its Python tools | Run the single contract suite below; it includes live repository checks and negative cases |
| Native Lua behaviour | Build once and exercise the affected behaviour in-game; include lifecycle, saves and handles when affected |
| Disabled-build integration | Add the disabled-build route when build inputs or disabled paths change |
| Workflow or prose only | Check affected metadata, links and workflow syntax |

```sh
python3 -m unittest discover -s tools/lua_api -p 'test_*.py'
```

The suite calls the LuaLS, native-inventory, public-contract, synchronization,
and CMake checks. Their individual CLI commands remain available for diagnosis;
do not run all five again before or after the suite.

During implementation, write tests with the code. Use focused Python tests or
syntax checks when useful; defer C++ builds, broad suites and generated refreshes
to batch acceptance. Reuse a passing build while its inputs are unchanged.
Tool-only or documentation-only changes do not need a game build.

Refresh generated outputs only when their declared inputs change, in dependency
order (native inventory, public contract, synchronization coverage).
Full corpus audits belong to corpus migration, parity claims, or EOC removal,
not every domain fix. Never hand-edit generated files.

Reuse passing evidence while its inputs and build configuration remain unchanged.
After a failure, diagnose narrowly and rerun the affected gate after the fix.
Report exactly what ran and what remains unverified.

## Completion and migration boundaries

- `planned`: no bounded implementation claim
- `primitive_available_unverified`: native building blocks only
- `bounded_implemented_unverified`: named shapes have implementation, declarations,
  migration and test source; other legal shapes remain outside the claim
- `implemented_unverified`: source exists, semantic acceptance is pending
- `*_verified`: requires native behaviour and real JSON/EOC evidence for the exact
  claimed scope

Keep migration TODOs classified with a source location: `auto_fix` (existing API,
fix the migrator), `manual_rewrite` (ordinary Lua rewrite), `platform_gap` (missing
native capability), or `semantic_choice` (human intent needed). Only
`platform_gap` drives new Platform core capabilities.

