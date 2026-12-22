extends SceneTree
## End-to-end check of the server over real WebSockets, in one process.
## Run with: godot --headless --path . --script res://tests/test_network.gd

const PORT: int = 19183

var _failures: int = 0
var _server: Node


class Client:
	var peer := WebSocketPeer.new()
	var messages: Array[Dictionary] = []

	func open(url: String) -> void:
		peer.connect_to_url(url)

	func poll() -> void:
		peer.poll()
		while peer.get_ready_state() == WebSocketPeer.STATE_OPEN and peer.get_available_packet_count() > 0:
			var parsed: Variant = JSON.parse_string(peer.get_packet().get_string_from_utf8())
			if parsed is Dictionary:
				messages.append(parsed)

	func send(message: Dictionary) -> void:
		peer.send_text(JSON.stringify(message))

	func last(type: String) -> Dictionary:
		for i in range(messages.size() - 1, -1, -1):
			if messages[i]["t"] == type:
				return messages[i]
		return {}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


## Polls everybody until the condition holds (or fails after the timeout).
func _wait_for(clients: Array, condition: Callable, what: String) -> void:
	var waited := 0.0
	while waited < 5.0:
		for c in clients:
			c.poll()
		if condition.call():
			return
		await create_timer(0.02).timeout
		waited += 0.02
	_check(false, "timeout waiting for " + what)


func _initialize() -> void:
	_run()


func _run() -> void:
	_server = load("res://server/server.tscn").instantiate()
	_server.port = PORT
	root.add_child(_server)
	await process_frame
	var a := Client.new()
	var b := Client.new()
	var clients := [a, b]
	a.open("ws://127.0.0.1:%d" % PORT)
	b.open("ws://127.0.0.1:%d" % PORT)
	await _wait_for(clients, func() -> bool: return not a.last("lobby").is_empty() and not b.last("lobby").is_empty(), "lobby messages")
	a.send({"t": "join", "name": "Anna"})
	await _wait_for(clients, func() -> bool: return b.last("lobby").get("players", []) == ["Anna"], "Anna in the lobby")
	b.send({"t": "join", "name": "anna"})
	await _wait_for(clients, func() -> bool: return b.last("error").get("code", "") == "name_taken", "name_taken")
	b.send({"t": "join", "name": "Ben"})
	await _wait_for(clients, func() -> bool: return a.last("lobby").get("players", []) == ["Anna", "Ben"], "both in the lobby")
	a.send({"t": "start"})
	await _wait_for(clients, func() -> bool: return not a.last("game").is_empty() and not b.last("game").is_empty(), "game state")
	var state := a.last("game")
	_check(state["players"].size() == 6 and state["hand"].size() == 3, "snapshot has six seats and my hand")
	_check(state["you"] != b.last("game")["you"], "different seats")
	b.peer.close()
	await _wait_for(clients, func() -> bool:
		var seat: int = b.last("game")["you"]
		return not a.last("game")["players"][seat]["human"], "bot takes over after disconnect")
	# garbage and oversized frames must not hurt the server
	a.peer.send_text("not json")
	a.peer.send_text("x".repeat(5000))
	a.send({"t": "bid", "bid": 0})
	await create_timer(0.3).timeout
	a.poll()
	_check(a.peer.get_ready_state() == WebSocketPeer.STATE_OPEN, "server survives garbage input")
	if _failures == 0:
		print("test_network: OK")
	quit(1 if _failures > 0 else 0)
