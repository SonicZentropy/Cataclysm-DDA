# `data/lua/` agent instructions

This subtree contains the sole BOYD Lua Platform runtime, examples, inventories,
and LuaLS declarations.  `LUA_FIRST_PLATFORM.md` is the architecture
specification for pure-Lua core and Mod authoring.

- `types/boyd_platform_v1.d.lua`, native Platform registrations, and generated
  Platform inventories are authoritative for the current Lua runtime contract.
- `LUA_FIRST_PLATFORM.md` is authoritative for BOYD Lua 0.1 platform design decisions.
- `LUA_FIRST_EOC_WORKFLOW.md` defines the active EOC-capability objective,
  domain-batch development cadence, and scoped acceptance gates.  Follow it
  for Lua-first EOC parity work.
- The accepted trust policy in `LUA_FIRST_PLATFORM.md` permits full standard
  libraries and external/native modules at the player's risk. Do not reintroduce
  sandbox tiers or mandatory global runtime quotas; preserve supported `boyd`
  correctness and lifetime checks. Trusted loading and discovery notices are
  implemented in source but still require native and startup acceptance; do not
  describe the accepted policy as shipped merely because source exists.
- Never hand-edit generated reference inventories; run their named generator.
- Do not add a second Lua runtime, capability sandbox, authored manifest, JSON
  loader, EOC runner, or EOC-key-shaped API. Useful native operations belong
  under the Platform contract; compatibility-only operations are deleted. The
  one allowed global bridge is the default-on Cataclysm-BN compatibility shim
  (`game`/`gapi`/`gdebug`/`coords`/enum tables), which only adapts the public
  `boyd` API to ease porting.
- Keep examples runnable and synchronized with declarations.
- `templates/minimal/` and `templates/complete/` contain no runtime JSON/EOC and are
  copied by `tools/create_lua_mod.py`; never make their suggested directories
  loader requirements.  The complete template's Mod-id token is replaced only
  in the scaffold staging directory before atomic installation.
  The scaffolder may add optional `.luarc.json` and a frozen `.boyd-sdk/` for
  editor use; neither is a runtime manifest, and `--no-editor` omits them.
- Platform Mods must not require a `lua/` subdirectory or author-maintained
  JSON manifest.  Templates may recommend structure but may not require it.
- JSON/EOC migration tooling, replacement ledgers, and platform semantic test
  sources are not part of this port; do not reintroduce them as hidden
  compatibility paths.

Follow `LUA_FIRST_EOC_WORKFLOW.md` for validation selection and cadence.
The single Lua contract gate includes live repository checks and tool regressions:

```sh
python3 -m unittest discover -s tools/lua_api -p 'test_*.py'
```

