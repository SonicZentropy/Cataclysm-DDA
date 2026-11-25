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

# Precompress large assets once so the server does not burn CPU per request.
# tower-http's ServeDir serves these when the client advertises br/gzip.
find build -maxdepth 1 -type f \( -name '*.wasm' -o -name '*.data' -o -name '*.js' -o -name '*.mjs' \) -size +1M | while read -r f; do
    brotli -q 5 -f -o "$f.br" "$f"
    gzip -9 -k -f "$f"
done
