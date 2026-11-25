# BOYD spectator

Viewers render tiles locally in plain JavaScript. They do not run the game and
do not download the WASM bundle, so a viewer connection costs one WebSocket.

- Stage 1: world frame export (`spectator_export.cpp`, hooks in `cata_tiles.cpp`)
  and tile rendering (`viewer.js`).
- Stage 2: message events in the same frame packet (`messages` array) shown in
  the viewer sidebar.
- Hosting: one Rust (axum) process serves the packaged game bundle and relays
  frames between a host and any number of viewers, per room.

## Frame format

```json
{"v":1,"turn":1234,"w":29,"h":25,
 "cam":{"x":71,"y":70,"z":0},
 "tiles":[{"x":0,"y":0,"id":"t_floor_center","light":3}],
 "messages":[{"time":"8:00:04 AM","text":"..."}]}
```

Tiles carry the resolved tileset id (`found_id`), not an atlas index, so the
viewer can look it up in `tile_config.json` including `additional_tiles`
variants. Coordinates are world position minus camera position, so the frame is
camera-relative. `light` is the engine's lit_level.

Native builds append frames to `spectator-frames.jsonl`; browser builds call
`window.boydSpectatorFrame(json)`.

## Build and run

From the repository root:

1. `bash build-scripts/package-web-cmake.sh` (produces `build/`)
2. `cargo build --release --manifest-path spectator/relay/Cargo.toml`
3. `spectator/relay/target/release/boyd-spectator-relay.exe . 8766`
4. Host: `http://localhost:8766/build/index.html?spectator=1&autostart=1&room=demo`
5. Viewer: `http://localhost:8766/spectator/viewer.html?room=demo`
6. Live host list: `http://localhost:8766/spectator/index.html` (reads `/rooms`)

Caveats that change the commands:
- `?spectator=1` installs the JS callback that turns frame export on. There is
  no environment variable in the browser.
- `?room=` selects a relay room (default `main`), so several hosts can stream
  at once; viewers subscribe to the same room.
- `?autostart=1` starts a random "Play Now" character without touching the
  menu. It exists for headless testing and demos.
- The relay serves the repository root: the game bundle is under `build/`, and
  the viewer reads `gfx/<tileset>/` directly because the packaged bundle ships
  tilesets as on-demand `.data` packages the viewer does not parse.
- `?relay=host:port` overrides the relay address used by the host page.

## Remaining work

- Compress frames (tiles change little between turns) and add a drop policy
  for slow viewers; the broadcast channel already reports lag.
- Authenticate hosts so arbitrary clients cannot publish into a room.
