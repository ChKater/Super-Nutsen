# Super Nutsen

Online card game in SNES-style pixel art, built with Godot 4 (GDScript). It is published as a web game and as native Linux/Windows builds (see the `Build Native*` workflows).

**Play:** https://chkater.github.io/Super-Nutsen/

Every push to `main` runs the tests, exports the Web build and deploys it to GitHub Pages
(see [.github/workflows/deploy.yml](.github/workflows/deploy.yml)).

Card art: [Pixel Plebes](https://greebles.itch.io/pixel-plebes) by Greebles, CC BY-ND 4.0
(artwork unmodified), or, with the "Classic cards" switch in the start menu, playing cards by
[Kenney](https://kenney.nl/assets/boardgame-pack), CC0. See [CREDITS.md](CREDITS.md).

## How online play works

One global game server hosts a single table for up to 6 players:

- Everybody who opens the game sees the lobby with the list of joined players.
- **Join** adds your name (unique, max. 9 characters) to the list; **Start Game** starts the game and fills the free seats with bots.
- Anybody who opens the game while it is running watches as a spectator (public information only, no hands).
- When a game ends, everybody returns to the lobby. If a player disconnects mid-game, a bot takes over the seat.

The protocol is documented in [shared/protocol.gd](shared/protocol.gd).

## Running the server

The server is a headless Godot process and speaks plain `ws://`. A browser on an `https://` page
(GitHub Pages) can only connect to a secure `wss://` address, so the server needs a TLS reverse proxy in front of it
(for example the NetBird reverse proxy).

```bash
docker compose up -d                    # pulls ghcr.io/chkater/super-nutsen-server, port 9080 (PORT can be changed)
godot --headless --path . res://server/server.tscn   # without Docker
```

The client finds the server like this (see [client/config.gd](client/config.gd)):
`?server=wss://host` in the page address (web) or `-- --server=wss://host` / the `SUPER_NUTSEN_SERVER` environment variable (native), then `ServerConfig.PUBLIC_URL`.
To play against a local server use `godot --path . -- --server=ws://127.0.0.1:9080`.
`PUBLIC_URL` is `wss://shelter-charting-shower.ngrok-free.dev`: an ngrok tunnel (free plan: 1 GB and 20,000 requests per month) from the home server to the internet. The ngrok agent runs next to the server on the ZimaOS (`ngrok http --url=... 9080`, host network, `NGROK_AUTHTOKEN` in the environment of the container).

## Publishing to Steam

[.github/workflows/build-native.yml](.github/workflows/build-native.yml) builds Linux and Windows on every push to `main`
(artifacts `linux-build` / `windows-build`) and, once configured, uploads both to Steam with
[game-ci/steam-deploy](https://github.com/game-ci/steam-deploy). The `steam` job is skipped while `STEAM_APP_ID` is unset.

One-time setup:

1. In Steamworks create a build account (permissions: *Edit App Metadata* and *Publish App Changes To Steam*) and two depots (Windows, Linux).
2. Run `steamcmd +login <user> <password> +quit` once locally, enter the Steam Guard code, then store `base64 config/config.vdf` as a secret.
3. Add these under *Settings → Secrets and variables → Actions*:
   - Secrets: `STEAM_USERNAME`, `STEAM_PASSWORD`, `STEAM_CONFIG_VDF`
   - Variables: `STEAM_APP_ID`, `STEAM_DEPOT_WINDOWS`, `STEAM_DEPOT_LINUX`, and optionally `STEAM_BRANCH`
4. In Steamworks set the launch options: `super_nutsen.exe` (Windows) and `super_nutsen.x86_64` (Linux).

Valve does not allow SteamCMD to set the `default` branch live. With `STEAM_BRANCH` empty the build is only uploaded;
set `STEAM_BRANCH` to a private branch (e.g. `beta`) to go live there automatically, and promote to `default` by hand on the Steamworks *Builds* page.

## Development

Requires Godot 4.8.

```bash
godot -e --path .                                   # editor
godot --path .                                      # run the client against the public server
godot --headless --path . --script res://tests/test_game.gd
python3 tools/gen_assets.py                         # regenerate pixel-art assets
```

## Layout

- `client/` – lobby, table and UI (shows the server state, sends moves)
- `shared/` – game rules, cards, bot AI and the protocol (used by client and server)
- `server/` – authoritative headless server: `room.gd` (logic), `server.gd` (WebSocket)
- `tests/` – headless tests
- `tools/` – asset generator
