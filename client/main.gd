extends Node
## Switches between the lobby and the table depending on what the server reports.

## Design resolution per orientation. Phones are small, so portrait gets a narrow design size: the
## whole picture is then scaled up instead of shrinking 640 design units into a ~375 px wide screen.
const LANDSCAPE_BASE := Vector2i(640, 360)
const PORTRAIT_BASE := Vector2i(280, 470)

var _net := Net.new()
var _lobby: Control
var _table: Control


func _ready() -> void:
	get_window().size_changed.connect(_update_content_scale)
	_update_content_scale()
	add_child(_net)
	_net.message_received.connect(_on_message)
	_net.state_changed.connect(_on_connection_changed)
	_show_lobby()
	_net.start(ServerConfig.url())


func _update_content_scale() -> void:
	var window := get_window()
	window.content_scale_size = PORTRAIT_BASE if window.size.x < window.size.y else LANDSCAPE_BASE


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
			var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()


func _on_message(message: Dictionary) -> void:
	match message.get("t"):
		"lobby":
			_show_lobby()
			_lobby.apply_lobby(message)
		"game":
			_show_table()
			_table.apply_snapshot(message)
		"event":
			if _table != null:
				_table.handle_event(message)
		"error":
			if _lobby != null:
				_lobby.show_error(str(message.get("code", "")))


## Losing the connection leaves the table: the seat is played by a bot from now on.
func _on_connection_changed(state: Net.State) -> void:
	if state != Net.State.OPEN:
		_show_lobby()
	_lobby.set_connected(state == Net.State.OPEN)


func _show_lobby() -> void:
	if _lobby != null:
		return
	if _table != null:
		_table.queue_free()
		_table = null
	_lobby = load("res://client/lobby.tscn").instantiate()
	_lobby.join_requested.connect(func(player_name: String) -> void: _net.send({"t": "join", "name": player_name}))
	_lobby.leave_requested.connect(func() -> void: _net.send({"t": "leave"}))
	_lobby.start_requested.connect(func() -> void: _net.send({"t": "start"}))
	add_child(_lobby)
	_lobby.set_connected(_net.state == Net.State.OPEN)


func _show_table() -> void:
	if _table != null:
		return
	if _lobby != null:
		_lobby.queue_free()
		_lobby = null
	_table = load("res://client/table.tscn").instantiate()
	_table.net = _net
	add_child(_table)
