extends Control
## Start screen: enter a name, join the lobby, see who is in, and start the game.

signal join_requested(player_name: String)
signal leave_requested
signal start_requested

const PANEL_SIZE := Vector2(300, 278)
## Keeps the panel off the screen edges on narrow (portrait phone) views.
const SCREEN_MARGIN: float = 8.0
const BUTTON_SIZE := Vector2(130, 22)
const FIELD_HEIGHT: float = 22.0
const SWITCH_SIZE := Vector2(32, 16)
const ERROR_TEXTS := {
	"name_invalid": "Please enter a name (max. 9 characters)",
	"name_taken": "That name is already taken",
	"lobby_full": "The lobby is full",
	"game_running": "A game is running right now",
	"not_joined": "Join the lobby first",
	"already_joined": "You are already in the lobby",
}

var players: Array[String] = []
var joined: bool = false
var max_players: int = Rules.MAX_PLAYERS
var connected: bool = false

var _name: String = ""
var _joined_name: String = ""
var _message: String = ""
var _hover := Vector2(-1, -1)
var _hits: Array[Dictionary] = []
var _blink: float = 0.0
## In the browser a real HTML input sits over the name field; elsewhere the keys are read directly.
var _web_input := WebTextInput.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	resized.connect(queue_redraw)
	_name = ClientProfile.player_name()
	if WebTextInput.is_available():
		_web_input.create(_name, PlayerNames.MAX_LENGTH)
		_web_input.changed.connect(_on_web_text_changed)
		_web_input.submitted.connect(_request_join)
		_web_input.focus_if_pointer_is_fine()


func _exit_tree() -> void:
	_web_input.destroy()


func _on_web_text_changed(value: String) -> void:
	_name = value.left(PlayerNames.MAX_LENGTH)
	_message = ""
	_blink = 0.0
	queue_redraw()


func apply_lobby(message: Dictionary) -> void:
	players.clear()
	for entry in message["players"]:
		players.append(str(entry))
	joined = bool(message["joined"])
	max_players = int(message["max"])
	if not joined:
		_joined_name = ""
	_message = ""
	queue_redraw()


func show_error(code: String) -> void:
	_message = ERROR_TEXTS.get(code, code)
	queue_redraw()


func set_connected(is_connected: bool) -> void:
	connected = is_connected
	queue_redraw()


func _process(delta: float) -> void:
	var before := int(_blink * 2.0) % 2
	_blink += delta
	if int(_blink * 2.0) % 2 != before:
		queue_redraw()


# ---------------------------------------------------------------- input


func _input(event: InputEvent) -> void:
	if WebTextInput.is_available() or not (event is InputEventKey) or not event.pressed or joined:
		return
	var key := event as InputEventKey
	if key.ctrl_pressed and key.keycode == KEY_V:
		for character in DisplayServer.clipboard_get().replace("\n", " "):
			_type(character)
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_request_join()
	elif key.keycode == KEY_BACKSPACE:
		_name = _name.left(maxi(_name.length() - 1, 0))
	elif key.unicode >= 32 and key.unicode != 127 and not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed:
		_type(char(key.unicode))
	else:
		return
	_message = ""
	_blink = 0.0
	queue_redraw()
	get_viewport().set_input_as_handled()


func _type(character: String) -> void:
	if _name.length() < PlayerNames.MAX_LENGTH and character.unicode_at(0) >= 32:
		_name += character


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = (event as InputEventMouseMotion).position
		queue_redraw()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
			return
		for hit in _hits:
			if hit["enabled"] and (hit["rect"] as Rect2).has_point(button.position):
				match hit["id"]:
					"join":
						_request_join()
					"leave":
						leave_requested.emit()
					"start":
						start_requested.emit()
					"classic_cards":
						ClientProfile.set_classic_cards(not ClientProfile.classic_cards())
						queue_redraw()
				return
		if not joined:
			_web_input.focus_if_pointer_is_fine()


func _request_join() -> void:
	var player_name := PlayerNames.normalize(_name)
	if player_name.is_empty():
		show_error("name_invalid")
		return
	_name = player_name
	_joined_name = player_name
	ClientProfile.set_player_name(player_name)
	join_requested.emit(player_name)


# -------------------------------------------------------------- drawing


func _draw() -> void:
	_hits.clear()
	PixelUI.scene(self, size)
	var panel_size := Vector2(minf(PANEL_SIZE.x, size.x - SCREEN_MARGIN * 2.0), PANEL_SIZE.y)
	var panel := Rect2(((size - panel_size) / 2.0 + Vector2(0, 16)).round(), panel_size)
	_draw_title(panel)
	PixelUI.ninepatch(self, PixelUI.ui("panel"), panel)
	var origin := panel.position
	PixelUI.text(self, origin + Vector2(16, 24), "Your name", PixelUI.FONT_SMALL, PixelUI.COLOR_DEEP, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	var field_rect := Rect2(origin + Vector2(16, 30), Vector2(panel_size.x - 32.0, FIELD_HEIGHT))
	_draw_field(field_rect)
	_web_input.place(field_rect, size)
	_web_input.set_visible(not joined)
	var can_act := connected
	var button_x := origin.x + (panel_size.x - BUTTON_SIZE.x) / 2.0
	if joined:
		_draw_button("leave", Rect2(button_x, origin.y + 60, BUTTON_SIZE.x, BUTTON_SIZE.y), "Leave", can_act)
	else:
		_draw_button("join", Rect2(button_x, origin.y + 60, BUTTON_SIZE.x, BUTTON_SIZE.y), "Join", can_act and not PlayerNames.normalize(_name).is_empty())
	PixelUI.text(self, origin + Vector2(16, 108), "Players in Lobby (%d/%d):" % [players.size(), max_players], PixelUI.FONT_SMALL, PixelUI.COLOR_DEEP, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	_draw_player_list(origin + Vector2(16, 124))
	_draw_button("start", Rect2(button_x, origin.y + 204, BUTTON_SIZE.x, BUTTON_SIZE.y), "Start Game", can_act and joined)
	_draw_switch("classic_cards", Rect2(origin + Vector2(16, 232), Vector2(panel_size.x - 32.0, SWITCH_SIZE.y)), "Classic cards", ClientProfile.classic_cards())
	_draw_status(origin + Vector2(panel_size.x / 2.0, 268), panel_size.x)


func _draw_title(panel: Rect2) -> void:
	var font := PixelUI.title_font()
	var pos := Vector2(0, panel.position.y - 14.0)
	for offset in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(2, 2)]:
		draw_string(font, pos + offset, "SUPER NUTSEN", HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, PixelUI.COLOR_INK)
	draw_string(font, pos, "SUPER NUTSEN", HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, PixelUI.COLOR_GOLD)


func _draw_field(rect: Rect2) -> void:
	PixelUI.ninepatch(self, PixelUI.ui("field" if joined else "field_active"), rect)
	var text_pos := rect.position + Vector2(8, 16)
	if _name.is_empty() and not joined:
		PixelUI.text(self, text_pos, "type your name", PixelUI.FONT_NORMAL, PixelUI.COLOR_MUTED, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	else:
		PixelUI.text(self, text_pos, _name, PixelUI.FONT_NORMAL, PixelUI.COLOR_MUTED if joined else PixelUI.COLOR_INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	if not joined and int(_blink * 2.0) % 2 == 0:
		draw_rect(Rect2(text_pos.x + PixelUI.text_width(_name, PixelUI.FONT_NORMAL) + 1.0, rect.position.y + 5.0, 1.0, 12.0), PixelUI.COLOR_INK)


func _draw_player_list(origin: Vector2) -> void:
	if players.is_empty():
		PixelUI.text(self, origin + Vector2(0, 0), "(nobody yet)", PixelUI.FONT_NORMAL, PixelUI.COLOR_MUTED, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
		return
	for i in players.size():
		var mine := joined and players[i].to_lower() == _joined_name.to_lower()
		var label := "- %s%s" % [players[i], " (you)" if mine else ""]
		PixelUI.text(self, origin + Vector2(0, i * 14.0), label, PixelUI.FONT_NORMAL, PixelUI.COLOR_DEEP if mine else PixelUI.COLOR_INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)


func _draw_button(id: String, rect: Rect2, label: String, enabled: bool) -> void:
	var hovered := enabled and rect.has_point(_hover)
	var kind := "button_hover" if hovered else ("button" if enabled else "button_disabled")
	PixelUI.ninepatch(self, PixelUI.ui(kind), rect)
	var color := PixelUI.COLOR_SHADOW if hovered else (PixelUI.COLOR_TEXT if enabled else PixelUI.COLOR_MUTED)
	PixelUI.text(self, rect.position + Vector2(0, 16), label, PixelUI.FONT_NORMAL, color, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, not hovered)
	_hits.append({"id": id, "rect": rect, "enabled": enabled})


## A label with an on/off switch at the right end of the row; the whole row is clickable.
func _draw_switch(id: String, row: Rect2, label: String, on: bool) -> void:
	var hovered := row.has_point(_hover)
	PixelUI.text(self, row.position + Vector2(0, 12), label, PixelUI.FONT_NORMAL, PixelUI.COLOR_DEEP if hovered else PixelUI.COLOR_INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	var track := Rect2(Vector2(row.end.x - SWITCH_SIZE.x, row.position.y), SWITCH_SIZE)
	draw_rect(track, PixelUI.COLOR_INK)
	draw_rect(track.grow(-2.0), PixelUI.COLOR_GOLD if on else PixelUI.COLOR_MUTED)
	var knob_x := track.end.x - 14.0 if on else track.position.x + 2.0
	draw_rect(Rect2(knob_x, track.position.y + 2.0, 12.0, 12.0), PixelUI.COLOR_TEXT)
	PixelUI.text(self, Vector2(track.position.x - 30.0, row.position.y + 12.0), "on" if on else "off", PixelUI.FONT_SMALL, PixelUI.COLOR_DEEP, HORIZONTAL_ALIGNMENT_RIGHT, 24.0, false)
	_hits.append({"id": id, "rect": row, "enabled": true})


func _draw_status(center_top: Vector2, width: float) -> void:
	var text := _message
	var color := PixelUI.COLOR_ALERT
	if not connected:
		text = "Connecting to the server ..."
		color = PixelUI.COLOR_SWIM
	elif text.is_empty():
		text = "Free seats are filled with bots."
		color = PixelUI.COLOR_DEEP
	PixelUI.text(self, center_top - Vector2(width / 2.0, 0), text, PixelUI.FONT_SMALL, color, HORIZONTAL_ALIGNMENT_CENTER, width, false)
