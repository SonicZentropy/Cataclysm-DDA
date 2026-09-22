# BOYD Lua-first Platform — port record

This branch (`lua`) brings the **Lua-first Platform v1** into Cataclysm-BOYD.
The authoritative, detailed port ledger lives outside this repository at
`Z:\workspace\Cataclysm\lua_port_notes.md`; this file is a short in-repo summary.

- **Source:** `Cataclysm-Cleanwater-Bomb` (pinned, read-only).
- **Namespace:** Lua module is `boyd` (`require("boyd")`, `boyd.*`); C++ files
  keep the `lua_platform_` prefix and the `cata::lua_platform` namespace.
- **Core mod id:** stays `dda`.
- **Build:** MSVC (`msvc-full-features/*`, `build_release.cmd`); CMake carries a
  matching switch. Enabled with `CATA_ENABLE_LUA_PLATFORM`.

## What is included

- `src/lua/**` — vendored Lua 5.4.8 (compiled as C).
- `src/sol/**` — sol2 3.3.0.
- `src/lua_platform_*.{h,cpp}` — the platform runtime, content staging, domain
  services, and the embedded `boyd.mod` SDK.
- `data/lua/**` — LuaLS declaration, generated native-inventory/contract/coverage
  references + schemas, authoring templates, and the architecture specification
  (`LUA_FIRST_PLATFORM.md`).
- `data/mods/Lua_Example_Mod/**` — runnable example, including the permanent
  native hook probe.
- `tools/lua_api/**`, `tools/create_lua_mod.py` — contract checkers/generators,
  editor SDK tooling, saved-state inspector, translation extractor.

## What is intentionally excluded

- JSON/EOC migration tooling, `Migrated_Core`, replacement ledgers, and `ai/*`
  metadata.
- The Platform Catch2 suite (native Lua behaviour is accepted in-game).
- The plant-EOC lifecycle hook (`invoke_plant_lifecycle_handlers`): BOYD has no
  `run_plant_eocs` / plant-growth-EOC subsystem.
- The builtin-mod manifest machinery.

## Contract gates

```sh
python3 -m unittest discover -s tools/lua_api -p 'test_*.py'
python3 tools/lua_api/check_luals_declarations.py
python3 tools/lua_api/check_platform_native_inventory.py
python3 tools/lua_api/check_platform_contract.py
python3 tools/lua_api/check_platform_coverage.py
python3 tools/lua_api/check_cmake_contract.py
```

`tools/lua_api/requirements.txt` pins `jsonschema`.
