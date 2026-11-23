#!/bin/bash
# Package the CMake/Emscripten (Lua-enabled) build into build/ for serving.
set -exo pipefail

: "${CMAKE_WEB_BUILD_DIR:=build-web-cmake}"
: "${EMSDK:=C:/emsdk}"

cp "$CMAKE_WEB_BUILD_DIR/src/cataclysm-tiles.js" .
cp "$CMAKE_WEB_BUILD_DIR/src/cataclysm-tiles.wasm" .

# file_packager inputs are relative paths; emcc itself needs a native temp dir.
export TMPDIR='.'
source "$EMSDK/emsdk_env.sh"
bash build-scripts/prepare-web.sh
