#!/bin/bash
# BOYD browser build (Option A): Emscripten + SDL3 + tiles.
# The fork's Lua platform is NOT included: the Makefile path does not define
# CATA_ENABLE_LUA_PLATFORM and src/lua/*.c is not part of C_SOURCES.
set -exo pipefail

: "${EMSDK:=C:/emsdk}"
: "${EMSCRIPTEN_SDL3_IMAGE_PREFIX:=C:/emsdk-sdl3-image}"
: "${JOBS:=8}"

source "$EMSDK/emsdk_env.sh"

# Native emcc cannot write to MSYS /tmp; give it a Windows-visible temp dir.
export TMPDIR="${TMPDIR_NATIVE:-C:/Users/KC/AppData/Local/hermes/cache/scratch}"

# Build ports serially once, otherwise -jN races Emscripten's port cache lock.
embuilder build zlib freetype harfbuzz sdl3 sdl3_ttf

# GNU Make 4.3 for Windows mangles the quoted find in JSON_SOURCES; override it.
make -j"$JOBS" JSON_SOURCES= NATIVE=emscripten CLANG=1 BACKTRACE=0 \
    TILES=1 TESTS=0 RUNTESTS=0 RELEASE=1 LINTJSON=0 cataclysm-tiles.js
