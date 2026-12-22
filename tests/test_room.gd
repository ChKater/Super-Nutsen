extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_room.gd

var _failures: int = 0
var _room: Room
var _inbox: Dictionary = {}
## Counters live in a dictionary because lambdas copy plain numbers.
var _stats: Dictionary = {"events": 0, "bad_events": 0}


func _init() -> void:
	_test_lobby_rules()
	_test_start_and_privacy()
	_test_full_game_and_return_to_lobby()
	_test_disconnects()
	_test_invalid_input()
	if _failures == 0:
		print("test_room: OK")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _new_room(seed_value: int) -> void:
	_room = Room.new()
	_room.rng.seed = seed_value
	_inbox.clear()
	_stats = {"events": 0, "bad_events": 0}
	_room.outgoing.connect(func(id: int, message: Dictionary) -> void:
		if not _inbox.has(id):
			_inbox[id] = []
		_inbox[id].append(message)
		if id == 1 and message["t"] == "event":
			_stats["events"] += 1
			for loss in message["losses"]:
				if loss["to"] != maxi(loss["from"] - 1, 0) or (loss["out"] and loss["from"] != 0):
					_stats["bad_events"] += 1)


func _connect(id: int) -> void:
	_room.client_connected(id)


func _send(id: int, message: Dictionary) -> void:
	_room.receive(id, message)


func _last(id: int, type: String) -> Dictionary:
	var messages: Array = _inbox.get(id, [])
	for i in range(messages.size() - 1, -1, -1):
		if messages[i]["t"] == type:
			return messages[i]
	return {}


func _last_error(id: int) -> String:
	var error := _last(id, "error")
	return error.get("code", "")


func _clear_inbox() -> void:
	_inbox.clear()


func _test_lobby_rules() -> void:
	_new_room(1)
	for id in [1, 2, 3]:
		_connect(id)
	_check(_last(1, "lobby")["players"] == [], "empty lobby on connect")
	_send(1, {"t": "join", "name": "  Anna "})
	_check(_last(2, "lobby")["players"] == ["Anna"], "everybody sees the new player")
	_check(_last(1, "lobby")["joined"] and not _last(2, "lobby")["joined"], "joined flag is per connection")
	_send(2, {"t": "join", "name": "anna"})
	_check(_last_error(2) == "name_taken", "names are unique ignoring case")
	_send(2, {"t": "join", "name": "   "})
	_check(_last_error(2) == "name_invalid", "empty name rejected")
	_send(2, {"t": "join", "name": "ThisNameIsTooLong"})
	_check(_last_error(2) == "name_invalid", "long name rejected")
	_send(2, {"t": "join", "name": "Ben"})
	_check(_last(3, "lobby")["players"] == ["Anna", "Ben"], "join order is kept")
	_send(1, {"t": "join", "name": "Anna2"})
	_check(_last_error(1) == "already_joined", "joining twice is rejected")
	_send(3, {"t": "start"})
	_check(_last_error(3) == "not_joined", "spectators in the lobby cannot start")
	_send(2, {"t": "leave"})
	_check(_last(3, "lobby")["players"] == ["Anna"], "leaving removes the name")
	_room.client_disconnected(1)
	_check(_last(3, "lobby")["players"] == [], "disconnect removes the name")
	for i in 6:
		_connect(10 + i)
		_send(10 + i, {"t": "join", "name": "P%d" % i})
	_connect(20)
	_send(20, {"t": "join", "name": "Extra"})
	_check(_last_error(20) == "lobby_full", "at most six players")


func _start_game_with(names: Array, seed_value: int) -> void:
	_new_room(seed_value)
	for i in names.size():
		_connect(i + 1)
		_send(i + 1, {"t": "join", "name": names[i]})
	_connect(99)
	_send(1, {"t": "start"})


func _test_start_and_privacy() -> void:
	_start_game_with(["Anna", "Ben"], 2)
	_check(_room.phase == Room.Phase.GAME, "game started")
	var state := _last(1, "game")
	var other := _last(2, "game")
	var watcher := _last(99, "game")
	_check(state["players"].size() == 6, "six seats")
	var humans := 0
	var names := {}
	for p in state["players"]:
		humans += 1 if p["human"] else 0
		names[p["name"].to_lower()] = true
		_check(not p.has("hand"), "no hand in public player data")
	_check(humans == 2 and names.size() == 6, "two humans, four bots, all names different")
	_check("anna" in names and "ben" in names, "human names are on the table")
	_check(state["you"] >= 0 and other["you"] >= 0 and state["you"] != other["you"], "humans get different seats")
	_check(watcher["you"] == -1 and watcher["hand"] == [], "spectator has no seat and no hand")
	_check(state["hand"].size() == 3 and other["hand"].size() == 3, "players see only their own three cards")
	_check(state["hand"] != other["hand"], "hands differ")
	_send(99, {"t": "join", "name": "Late"})
	_check(_last_error(99) == "game_running", "joining a running game is rejected")
	_send(99, {"t": "card", "id": 0})
	_check(_last_error(99) == "spectator", "spectators cannot play")


## Plays whatever humans are asked to do, with the shared bot logic.
func _human_turn(human_ids: Array) -> void:
	var game := _room.game
	if _room.get("_hold") != "" or game.phase == Game.Phase.GAME_OVER:
		return
	var seat := game.actor()
	var conn: int = _room.get("_seat_conn")[seat]
	if conn == -1 or not conn in human_ids:
		return
	match game.phase:
		Game.Phase.CHOOSING_DIRECTION:
			_send(conn, {"t": "direction", "up": true})
		Game.Phase.BIDDING:
			_send(conn, {"t": "bid", "bid": Bot.choose_bid(game, seat)})
		Game.Phase.PLAYING:
			_send(conn, {"t": "card", "id": Bot.choose_card(game, seat)})


func _test_full_game_and_return_to_lobby() -> void:
	_start_game_with(["Anna", "Ben"], 3)
	var saw_trick_hold := false
	var rounds := 0
	var steps := 0
	while _room.phase == Room.Phase.GAME and steps < 200000:
		steps += 1
		_human_turn([1, 2])
		_room.tick(0.1)
		if _room.game != null:
			rounds = _room.game.rounds_finished
		var state := _last(1, "game")
		if state.get("hold", "") == "trick" and state["trick"].size() > 0 and state["winner"] >= 0:
			saw_trick_hold = true
		if steps % 50 == 0:
			_clear_inbox_keep_latest()
	_check(_room.phase == Room.Phase.LOBBY, "game ended and the room returned to the lobby (steps %d)" % steps)
	_check(saw_trick_hold, "the finished trick stays visible during the pause")
	for id in [1, 2, 99]:
		var lobby := _last(id, "lobby")
		_check(lobby.get("players", ["x"]) == [] and lobby.get("joined", true) == false, "connection %d is back at an empty lobby" % id)
	_send(1, {"t": "join", "name": "Anna"})
	_check(_last(99, "lobby")["players"] == ["Anna"], "everybody can join the next game")
	_check(rounds > 3 and _stats["events"] == rounds, "one round_end event per round (%d events, %d rounds)" % [_stats["events"], rounds])
	_check(_stats["bad_events"] == 0, "every loss event matches the lives")


## Keeps memory small in long runs without losing the latest messages.
func _clear_inbox_keep_latest() -> void:
	for id in _inbox.keys():
		var messages: Array = _inbox[id]
		if messages.size() > 20:
			_inbox[id] = messages.slice(messages.size() - 20)


func _test_disconnects() -> void:
	_start_game_with(["Anna", "Ben"], 4)
	var seat_of_anna: int = _last(1, "game")["you"]
	_room.client_disconnected(1)
	var state := _last(2, "game")
	_check(not state["players"][seat_of_anna]["human"], "a bot takes over the seat of a leaving player")
	_check(state["players"][seat_of_anna]["name"] == "Anna", "the seat keeps its name")
	var steps := 0
	while _room.phase == Room.Phase.GAME and steps < 200000:
		steps += 1
		_human_turn([2])
		_room.tick(0.1)
		if steps % 50 == 0:
			_clear_inbox_keep_latest()
	_check(_room.phase == Room.Phase.LOBBY, "the game finishes with the remaining human")
	# Last human leaves: the game is abandoned immediately.
	_start_game_with(["Cleo"], 5)
	_check(_room.phase == Room.Phase.GAME, "second game started")
	_room.client_disconnected(1)
	_check(_room.phase == Room.Phase.LOBBY, "no humans left: back to the lobby")
	_check(_last(99, "lobby")["players"] == [], "spectators see the lobby again")


func _test_invalid_input() -> void:
	_start_game_with(["Anna", "Ben"], 6)
	var game := _room.game
	# a human who is not the actor tries to act
	var conn_of_actor: int = _room.get("_seat_conn")[game.actor()]
	var intruder := 1 if conn_of_actor != 1 else 2
	_send(intruder, {"t": "bid", "bid": 0})
	_check(_last_error(intruder) == "invalid_move", "acting out of turn is rejected")
	_send(1, {"t": "bid", "bid": "banana"})
	_send(1, {"t": "card", "id": {"x": 1}})
	_send(1, {"t": "direction", "up": "yes"})
	_send(1, {"t": "join", "name": 5})
	_send(1, {"t": "unknown"})
	_send(1, {})
	_send(1, {"t": ["join"]})
	_room.receive(12345, {"t": "start"})
	_check(_room.phase == Room.Phase.GAME, "garbage input does not break the room")
