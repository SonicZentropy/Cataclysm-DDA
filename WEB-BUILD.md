# BOYD browser build (Option A)

Status: experimental. This branch ports the Makefile Emscripten target using the
`nornagon/play-cdda` patch set (Emscripten 6.0.8, SDL3, on-demand tilesets).

## Prerequisites

- Emscripten 6.0.8 at `C:/emsdk` (`emsdk install 6.0.8 && emsdk activate 6.0.8`)
- A static WASM SDL3_image install at `C:/emsdk-sdl3-image`, built with
  `scripts/build-sdl3-image.sh` from `nornagon/play-cdda`
- `jq`, `cmake`, `ninja`, `perl`

## Build

```bash
bash build-scripts/build-web-boyd.sh      # emits cataclysm-tiles.js + .wasm
source C:/emsdk/emsdk_env.sh
export TMPDIR='.'                         # file_packager input paths are relative
bash build-scripts/prepare-web.sh         # emits build/ bundle (data + tilesets)
```

Serve `build/` over HTTP (e.g. `python -m http.server -d build`) and open
`index.html`. `emrun build/index.html` also works.

## Known limitations

- The Lua platform is **not** included. The Makefile path does not define
  `CATA_ENABLE_LUA_PLATFORM`; 60 `src/lua_platform_*.cpp` compile to nothing and
  the disabled stub route is used. Full Lua parity is Option B.
- `-Werror` is disabled for this target: the fork's MSVC-oriented code raises
  clang warnings that are not runtime errors.
- Sound is off (`SDL3_mixer` has no Emscripten port).
- Saves persist through IDBFS in the browser, not the native save directory.
