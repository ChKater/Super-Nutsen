class_name Protocol
extends RefCounted
## Constants and message format shared by client and server.
##
## All messages are JSON objects sent as WebSocket text frames, with a "t" (type) field.
## Numbers arrive as floats after JSON parsing, so receivers cast with int().
##
## Client -> server
##   {"t": "join", "name": String}          enter the lobby (only while no game is running)
##   {"t": "leave"}                         leave the lobby
##   {"t": "start"}                         start the game (joined players only); bots fill the free seats
##   {"t": "direction", "up": bool}         dealer chooses whether the card count rises
##   {"t": "bid", "bid": int}
##   {"t": "card", "id": int}               card id as in Card.id
##
## Server -> client
##   {"t": "lobby", "players": [String], "joined": bool, "max": int}
##   {"t": "game", ...}                     personalised snapshot, see Room.game_state_for()
##   {"t": "event", "kind": "round_end", "losses": [{seat, from, to, out}]}   sent just before the snapshot
##   {"t": "error", "code": String}         e.g. name_invalid, name_taken, lobby_full, game_running, not_joined

const VERSION: int = 1
const DEFAULT_PORT: int = 9080
## Longest accepted text frame; anything bigger is dropped.
const MAX_MESSAGE_BYTES: int = 2048
