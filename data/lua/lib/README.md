# Shared Lua modules

`require("lib.<name>")` and `require("bn.lib.<name>")` resolve here, at
`<data>/lua/lib/<name>.lua` (or `<name>/init.lua`). This mirrors Cataclysm-BN's
shared library directory so BN mods that `require("lib.*")` port with no edits.

- A Mod may shadow any shared name with its own `lib/<name>.lua`; the Mod-local
  searcher runs first and this directory is only a fallback.
- Modules are ordinary Lua; they are not sandboxed and run in the requiring
  Mod's Lua state.
- Keep third-party pure-Lua libraries here only when they are safe to share.
