class_name Room
extends RefCounted
## Authoritative lobby and game logic of the server. It knows nothing about sockets:
## the transport feeds it messages (receive) and time (tick) and forwards `outgoing`.

signal outgoing(conn_id: int, message: Dictionary)

const BOT_DELAY: float = 0.7
## Long enough for clients to show the last card and push the trick over to its winner.
const TRICK_PAUSE: float = 1.6
## Long enough for clients to show the summary and the exploding hearts.
const ROUND_PAUSE: float = 3.4
## How long the winners stay on screen before everybody returns to the lobby.
const OVER_PAUSE: float = 9.0

enum Phase { LOBBY, GAME }

var phase: Phase = Phase.LOBBY
var game: Game
var rng := RandomNumberGenerator.new()

var _connections: Dictionary = {}
## Joined connection ids in join order, and their names.
var _lobby: Array[int] = []
var _names: Dictionary = {}
## seat -> connection id; -1 means a bot plays that seat (also after a human has left).
var _seat_conn: Array[int] = []
## "", "trick" or "round": the table stays frozen so clients can show what just happened.
var _hold: String = ""
var _hold_left: float = 0.0
var _bot_wait: float = 0.0
var _over_left: float = 0.0


func _init() -> void:
	rng.randomize()


func client_connected(id: int) -> void:
	_connections[id] = true
	_send_state(id)


func client_disconnected(id: int) -> void:
	_connections.erase(id)
	if phase == Phase.LOBBY:
		if id in _lobby:
			_lobby.erase(id)
			_names.erase(id)
			_broadcast_lobby()
		return
	var seat := _seat_conn.find(id)
	if seat < 0:
		return
	_seat_conn[seat] = -1
	if _human_seats() == 0:
		_reset_to_lobby()
	else:
		_broadcast_game()


func receive(id: int, message: Dictionary) -> void:
	if not _connections.has(id):
		return
	match str(message.get("t", "")):
		"join":
			_join(id, str(message.get("name", "")) if typeof(message.get("name")) == TYPE_STRING else "")
		"leave":
			_leave(id)
		"start":
			_start(id)
		"direction":
			if typeof(message.get("up")) == TYPE_BOOL:
				_act(id, "direction", message["up"])
		"bid":
			if _is_number(message.get("bid")):
				_act(id, "bid", int(message["bid"]))
		"card":
			if _is_number(message.get("id")):
				_act(id, "card", int(message["id"]))


func tick(delta: float) -> void:
	if phase != Phase.GAME:
		return
	if _hold != "":
		_hold_left -= delta
		if _hold_left <= 0.0:
			_end_hold()
		return
	if game.phase == Game.Phase.GAME_OVER:
		_over_left -= delta
		if _over_left <= 0.0:
			_reset_to_lobby()
		return
	var seat := game.actor()
	if _seat_conn[seat] != -1:
		return
	_bot_wait += delta
	if _bot_wait >= BOT_DELAY:
		_bot_act(seat)


## Snapshot of the table for one connection. Only that connection's own hand is included.
func game_state_for(id: int) -> Dictionary:
	var you := _seat_conn.find(id)
	var summary := _summary()
	var by_seat := {}
	for entry in summary:
		by_seat[entry["seat"]] = entry
	var players: Array[Dictionary] = []
	for p in game.players:
		var bid := p.bid
		var tricks := p.tricks
		if _hold == "round" and by_seat.has(p.seat):
			bid = by_seat[p.seat]["bid"]
			tricks = by_seat[p.seat]["tricks"]
		players.append({"name": p.display_name, "lives": p.lives, "bid": bid, "tricks": tricks, "out": p.eliminated, "human": _seat_conn[p.seat] != -1})
	var trick: Array[Dictionary] = []
	for entry in (game.last_trick if _hold != "" else game.current_trick):
		trick.append({"seat": entry["seat"], "card": (entry["card"] as Card).id})
	var hand: Array[int] = []
	var allowed: Array[int] = []
	if you >= 0:
		for card in game.players[you].hand:
			hand.append(card.id)
		if _hold == "" and game.phase == Game.Phase.BIDDING:
			allowed = game.allowed_bids(you)
	var show_summary := _hold == "round" or game.phase == Game.Phase.GAME_OVER
	return {
		"t": "game",
		"you": you,
		"phase": _phase_name(),
		"dealer": game.dealer,
		"turn": game.actor(),
		"round": game.round_number,
		"cards": game.card_count,
		"dir": game.direction,
		"players": players,
		"trick": trick,
		"hold": _hold,
		"winner": game.last_trick_winner if _hold != "" else -1,
		"summary": summary if show_summary else [],
		"winners": game.winners,
		"hand": hand,
		"allowed": allowed,
	}


func lobby_state_for(id: int) -> Dictionary:
	var names: Array[String] = []
	for conn in _lobby:
		names.append(_names[conn])
	return {"t": "lobby", "players": names, "joined": id in _lobby, "max": Rules.MAX_PLAYERS}


func _join(id: int, raw_name: String) -> void:
	if phase != Phase.LOBBY:
		_error(id, "game_running")
		return
	if id in _lobby:
		_error(id, "already_joined")
		return
	var name := PlayerNames.normalize(raw_name)
	var check: Array[String] = [name]
	if not PlayerNames.validate(check).is_empty():
		_error(id, "name_invalid")
		return
	if _lobby.size() >= Rules.MAX_PLAYERS:
		_error(id, "lobby_full")
		return
	for other in _names.values():
		if str(other).to_lower() == name.to_lower():
			_error(id, "name_taken")
			return
	_lobby.append(id)
	_names[id] = name
	_broadcast_lobby()


func _leave(id: int) -> void:
	if phase == Phase.LOBBY and id in _lobby:
		_lobby.erase(id)
		_names.erase(id)
		_broadcast_lobby()


func _start(id: int) -> void:
	if phase != Phase.LOBBY:
		_error(id, "game_running")
	elif not id in _lobby:
		_error(id, "not_joined")
	else:
		_start_game()


func _start_game() -> void:
	var human_names: Array[String] = []
	for id in _lobby:
		human_names.append(_names[id])
	var seats: Array[Dictionary] = []
	for id in _lobby:
		seats.append({"conn": id, "name": _names[id]})
	for bot_name in BotNames.pick(Rules.MAX_PLAYERS - _lobby.size(), rng, human_names):
		seats.append({"conn": -1, "name": bot_name})
	for i in range(seats.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := seats[i]
		seats[i] = seats[j]
		seats[j] = tmp
	game = Game.new(Rules.MAX_PLAYERS, rng)
	_seat_conn.clear()
	for seat in seats.size():
		game.players[seat].display_name = seats[seat]["name"]
		_seat_conn.append(seats[seat]["conn"])
	_lobby.clear()
	_names.clear()
	phase = Phase.GAME
	_hold = ""
	_hold_left = 0.0
	_bot_wait = 0.0
	_over_left = 0.0
	_broadcast_game()


func _act(id: int, kind: String, value: Variant) -> void:
	if phase != Phase.GAME:
		_error(id, "no_game")
		return
	var seat := _seat_conn.find(id)
	if seat < 0:
		_error(id, "spectator")
	elif _hold != "" or game.phase == Game.Phase.GAME_OVER:
		_error(id, "not_your_turn")
	elif not _perform(seat, kind, value):
		_error(id, "invalid_move")


## Applies a move for a human or a bot. Returns false if the rules reject it.
func _perform(seat: int, kind: String, value: Variant) -> bool:
	var rounds_before := game.rounds_finished
	var result: Game.Result = Game.Result.WRONG_PHASE
	match kind:
		"direction":
			result = game.choose_direction(seat, bool(value))
		"bid":
			result = game.place_bid(seat, int(value))
		"card":
			result = game.play_card(seat, int(value))
	if result != Game.Result.OK:
		return false
	_bot_wait = 0.0
	if kind == "card" and game.current_trick.is_empty():
		_hold = "trick"
		_hold_left = TRICK_PAUSE
		if game.rounds_finished != rounds_before:
			_hold = "round"
			_hold_left = ROUND_PAUSE
			_broadcast({"t": "event", "kind": "round_end", "losses": _losses()})
	_broadcast_game()
	return true


func _bot_act(seat: int) -> void:
	match game.phase:
		Game.Phase.CHOOSING_DIRECTION:
			_perform(seat, "direction", Bot.choose_direction(rng))
		Game.Phase.BIDDING:
			_perform(seat, "bid", Bot.choose_bid(game, seat))
		Game.Phase.PLAYING:
			_perform(seat, "card", Bot.choose_card(game, seat))


func _end_hold() -> void:
	_hold = ""
	_bot_wait = 0.0
	if game.phase == Game.Phase.GAME_OVER:
		_over_left = OVER_PAUSE
	_broadcast_game()


func _reset_to_lobby() -> void:
	phase = Phase.LOBBY
	game = null
	_seat_conn.clear()
	_lobby.clear()
	_names.clear()
	_hold = ""
	_broadcast_lobby()


func _human_seats() -> int:
	var count := 0
	for conn in _seat_conn:
		if conn != -1:
			count += 1
	return count


func _phase_name() -> String:
	match game.phase:
		Game.Phase.CHOOSING_DIRECTION:
			return "direction"
		Game.Phase.BIDDING:
			return "bidding"
		Game.Phase.PLAYING:
			return "playing"
	return "over"


func _summary() -> Array[Dictionary]:
	var summary: Array[Dictionary] = []
	for entry in game.last_round:
		summary.append({"seat": entry["seat"], "bid": entry["bid"], "tricks": entry["tricks"], "from": entry["lives_before"], "to": entry["lives_after"], "out": entry["eliminated"]})
	return summary


func _losses() -> Array[Dictionary]:
	var losses: Array[Dictionary] = []
	for entry in _summary():
		if entry["bid"] != entry["tricks"]:
			losses.append({"seat": entry["seat"], "from": entry["from"], "to": entry["to"], "out": entry["out"]})
	return losses


func _send_state(id: int) -> void:
	outgoing.emit(id, lobby_state_for(id) if phase == Phase.LOBBY else game_state_for(id))


func _broadcast_lobby() -> void:
	for id in _connections:
		outgoing.emit(id, lobby_state_for(id))


func _broadcast_game() -> void:
	for id in _connections:
		outgoing.emit(id, game_state_for(id))


func _broadcast(message: Dictionary) -> void:
	for id in _connections:
		outgoing.emit(id, message)


func _error(id: int, code: String) -> void:
	outgoing.emit(id, {"t": "error", "code": code})


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
