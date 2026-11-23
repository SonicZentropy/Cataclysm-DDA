# BOYD spectator prototype

Two-stage spectator path. Viewers render tiles locally in plain JavaScript;
they do not run the game and do not download the WASM bundle.

- Stage 1: world frame export (`spectator_export.cpp`, hooks in `cata_tiles.cpp`)
  and tile rendering (`viewer.js`).
- Stage 2: message events in the same frame packet (`messages` array) shown in
  the viewer sidebar.

## Frame format

```json
{"v":1,"turn":0,"w":40,"h":24,"tileWidth":20,"tileHeight":20,
 "cam":{"x":0,"y":0,"z":0},
 "tiles":[{"x":0,"y":0,"sid":123,"fg":1,"light":3}],
 "messages":[{"turn":0,"text":"..."}]}
```

`sid` is the tileset sprite index. Native builds append frames to
`spectator-frames.jsonl`; browser builds call `window.boydSpectatorFrame(json)`.

## Build and run

1. `cargo build --release` (in `spectator/relay`)
2. `node spectator/tools/make-demo-frame.js`
3. `./target/release/boyd-spectator-relay.exe ../..`
4. Open `http://localhost:8766/spectator/viewer.html?tileset=UltimateCataclysm`
5. Open the game bundle as `index.html?spectator=1&relay=localhost:8766`

Caveats that change the commands:
- The relay serves the repository root so the viewer can fetch `gfx/<tileset>/`.
- `?spectator=1` installs the JS callback that turns frame export on; there is
  no environment variable in the browser.
- The demo frame is synthetic (real tile ids, generated pattern) and exists to
  test the viewer without a running game.

## Remaining work

- The engine hook records sprite indices and screen coordinates; verify the
  coordinate mapping against real gameplay frames before relying on it.
- Replace the WebSocket relay with precompressed frame broadcast and add
  backpressure/drop policies for slow viewers.
- Add host-side message capture (currently an empty `messages` array).
