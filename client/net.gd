class_name Net
extends Node
## WebSocket connection to the game server. Reconnects automatically.

signal message_received(message: Dictionary)
signal state_changed(state: State)

enum State { CLOSED, CONNECTING, OPEN }

## Reconnect attempts back off from MIN to MAX seconds. The public tunnel counts every
## attempt against a monthly request quota, so a dead server must not be hammered.
const MIN_RETRY_DELAY: float = 2.0
const MAX_RETRY_DELAY: float = 60.0

var state: State = State.CLOSED
var _url: String = ""
var _peer: WebSocketPeer
var _retry_in: float = 0.0
var _retry_delay: float = MIN_RETRY_DELAY


func start(url: String) -> void:
	_url = url
	_connect()


func send(message: Dictionary) -> void:
	if state == State.OPEN:
		_peer.send_text(JSON.stringify(message))


func _connect() -> void:
	_peer = WebSocketPeer.new()
	if _peer.connect_to_url(_url) == OK:
		_set_state(State.CONNECTING)
	else:
		_peer = null
		_set_state(State.CLOSED)
		_schedule_retry()


func _schedule_retry() -> void:
	_retry_in = _retry_delay
	_retry_delay = minf(_retry_delay * 2.0, MAX_RETRY_DELAY)


func _process(delta: float) -> void:
	if _peer == null:
		if _url != "":
			_retry_in -= delta
			if _retry_in <= 0.0:
				_connect()
		return
	_peer.poll()
	match _peer.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			_retry_delay = MIN_RETRY_DELAY
			_set_state(State.OPEN)
			while _peer.get_available_packet_count() > 0:
				var json := JSON.new()
				if json.parse(_peer.get_packet().get_string_from_utf8()) == OK and json.data is Dictionary:
					message_received.emit(json.data)
		WebSocketPeer.STATE_CLOSED:
			_peer = null
			_set_state(State.CLOSED)
			_schedule_retry()


func _set_state(new_state: State) -> void:
	if new_state != state:
		state = new_state
		state_changed.emit(state)
