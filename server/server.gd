extends Node
## WebSocket transport for the Room. Run with:
##   godot --headless --path . res://server/server.tscn
## The port comes from the PORT environment variable, or from "-- --port=1234", or Protocol.DEFAULT_PORT.
## It speaks plain ws://; TLS (wss://) is terminated by the reverse proxy in front of it.

const MAX_CONNECTIONS: int = 200
## Clients sending more messages per second than this are disconnected.
const MAX_MESSAGES_PER_SECOND: float = 30.0
const HANDSHAKE_TIMEOUT: float = 10.0

## Set before the node enters the tree to override the port (used by tests).
var port: int = -1

var _room := Room.new()
var _tcp := TCPServer.new()
var _next_id: int = 1
var _pending: Array[Dictionary] = []
var _clients: Dictionary = {}


func _ready() -> void:
	if port < 0:
		port = _configured_port()
	var error := _tcp.listen(port)
	if error != OK:
		push_error("Cannot listen on port %d (error %d)" % [port, error])
		get_tree().quit(1)
		return
	_room.outgoing.connect(_send_to)
	print("Super Nutsen server, protocol v%d, listening on port %d" % [Protocol.VERSION, port])


func _configured_port() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port=") and arg.trim_prefix("--port=").is_valid_int():
			return int(arg.trim_prefix("--port="))
	var from_env := OS.get_environment("PORT")
	return int(from_env) if from_env.is_valid_int() else Protocol.DEFAULT_PORT


func _process(delta: float) -> void:
	_accept_connections()
	_promote_pending(delta)
	for id in _clients.keys():
		_poll_client(id, delta)
	_room.tick(delta)


func _exit_tree() -> void:
	_tcp.stop()


func _accept_connections() -> void:
	while _tcp.is_connection_available():
		var stream := _tcp.take_connection()
		if _pending.size() + _clients.size() >= MAX_CONNECTIONS:
			stream.disconnect_from_host()
			continue
		var peer := WebSocketPeer.new()
		peer.max_queued_packets = 64
		peer.heartbeat_interval = 20.0
		peer.accept_stream(stream)
		_pending.append({"peer": peer, "age": 0.0})


## Connections become clients once the WebSocket handshake is complete.
func _promote_pending(delta: float) -> void:
	var still_pending: Array[Dictionary] = []
	for entry in _pending:
		var peer: WebSocketPeer = entry["peer"]
		peer.poll()
		entry["age"] += delta
		match peer.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				var id := _next_id
				_next_id += 1
				_clients[id] = {"peer": peer, "budget": MAX_MESSAGES_PER_SECOND}
				_room.client_connected(id)
			WebSocketPeer.STATE_CLOSED:
				pass
			_:
				if entry["age"] < HANDSHAKE_TIMEOUT:
					still_pending.append(entry)
	_pending = still_pending


func _poll_client(id: int, delta: float) -> void:
	var client: Dictionary = _clients[id]
	var peer: WebSocketPeer = client["peer"]
	peer.poll()
	client["budget"] = minf(client["budget"] + delta * MAX_MESSAGES_PER_SECOND, MAX_MESSAGES_PER_SECOND)
	while peer.get_ready_state() == WebSocketPeer.STATE_OPEN and peer.get_available_packet_count() > 0:
		var packet := peer.get_packet()
		if client["budget"] < 1.0:
			peer.close(1008, "rate limit")
			break
		client["budget"] -= 1.0
		if not peer.was_string_packet() or packet.size() > Protocol.MAX_MESSAGE_BYTES:
			continue
		var json := JSON.new()
		if json.parse(packet.get_string_from_utf8()) == OK and json.data is Dictionary:
			_room.receive(id, json.data)
	if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_clients.erase(id)
		_room.client_disconnected(id)


func _send_to(id: int, message: Dictionary) -> void:
	if _clients.has(id):
		var peer: WebSocketPeer = _clients[id]["peer"]
		if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			peer.send_text(JSON.stringify(message))
