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

The default spectator stream is **whole-window pixels**. The host page forces
`preserveDrawingBuffer` on the game's WebGL context before SDL creates it, then
polls the canvas for `toDataURL("image/webp")` changes every 220 ms. Because it
captures the finished canvas, viewers get the sidebar, menus, UI overlays,
rotation, height offsets and lightmap colour exactly as the player sees them.

```json
{"v":2,"w":1280,"h":800,"img":"data:image/webp;base64,..."}
```

Frames are throttled to about 5 per second and only sent while the host is
drawing. `?tiles=1` on the host page keeps the older sprite-frame path, which
sends per-sprite draw rects plus a one-time atlas table (useful for debugging
and for viewers that want semantics):

```json
{"v":1,"turn":1234,"clock":"8:00:04 AM","w":29,"h":25,
 "cam":{"x":71,"y":70,"z":0},
 "tiles":[{"x":448,"y":384,"w":32,"h":36,"sid":9740,"light":3}],
 "messages":[{"time":"8:00:04 AM","text":"..."}]}
```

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
- `BOYD_HOST_TOKEN=secret` on the server makes hosts pass `?token=secret`
  before they can publish into a room. Viewers never need the token.
- The package step writes `.br`/`.gz` siblings for large assets; the server
  serves them directly and falls back to on-the-fly compression. Static files
  are sent with `Cache-Control: public, max-age=300, must-revalidate`.

## Remaining work

- Compress frames (tiles change little between turns) and add a drop policy
  for slow viewers; the broadcast channel already reports lag.
- Authenticate hosts so arbitrary clients cannot publish into a room.
