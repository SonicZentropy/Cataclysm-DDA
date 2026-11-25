# Deploying the game and spectator relay

One binary serves the game bundle, the viewer, the tileset assets and the
frame relay. Each player runs their own WASM instance locally, so the server is
static-file + WebSocket only — no game process per player.

## What the server needs

- `build/` from `bash build-scripts/package-web-cmake.sh` (the game bundle)
- `spectator/` from the repository (viewer pages)
- `gfx/<tileset>/` from the repository (viewer tileset images)
- the relay binary: `cargo build --release --manifest-path spectator/relay/Cargo.toml`

Run it from a directory that contains all three:

```bash
cd /srv/boyd        # holds build/, spectator/, gfx/ and the relay binary
./spectator/relay/target/release/boyd-spectator-relay . 8766
```

`build-root` defaults to `.`, and the port defaults to `8766`. Discovery lives
at `/rooms`; the viewer list is `/spectator/index.html`.

## Reverse proxy and TLS

Browsers require `https` for anything public, and the page switches to `wss`
automatically when served over TLS. Caddy is the shortest path:

```
game.example.org {
    encode zstd gzip
    reverse_proxy 127.0.0.1:8766
}
```

Caddy terminates TLS, forwards WebSocket upgrades, and adds a second
compression layer; the binary already brotli-compresses large assets on the
fly. If you put Cloudflare or another CDN in front, disable its buffering for
`/ws/*` and keep WebSocket support enabled.

## Bandwidth and caching

- The WASM is ~55 MB on disk and ~13 MB brotli-compressed.
- First load also pulls the data bundle and one tileset package; later visits
  reuse IDBFS and the browser cache.
- The relay sends about 37 KB per frame, and a turn-based host only redraws on
  state change (well under 1 frame/s while idle), so spectator traffic is small
  compared with the initial download.
- Serve `index.html` with revalidation and treat the hashed-free asset names as
  short-lived; a rebuild changes them in place.

## Rooms and privacy

- `?room=name` on the host page selects a stream; viewers pass the same room.
  Default is `main`. Room names are limited to 64 characters of
  `[A-Za-z0-9-_]`.
- Start the server with `BOYD_HOST_TOKEN=secret` to require `?token=secret` on
  host connections. Without it, anyone who can reach the relay can publish into
  any room name. Viewers never need the token.
- Frames larger than 4 MB are dropped by the relay, and each room's broadcast
  buffer holds 128 frames so a slow viewer loses old frames instead of stalling
  the host.
- The viewer never receives save data or input events, only the rendered window.

## Saves

Saves live in the browser's IndexedDB (IDBFS), per origin and per browser.
Nothing is stored on the server, so a player who switches devices or clears
site data starts over. The page has an "export saves" control for backups.

## Health checks

```bash
curl -fsS http://127.0.0.1:8766/rooms
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8766/build/index.html
```

`/rooms` returning `[]` is healthy and means nobody is streaming.
