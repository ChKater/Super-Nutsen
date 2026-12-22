extends Control
## The table: shows the state the server sends and forwards the player's moves.
## Layout is in design units (640x360 reference); the engine renders at native
## resolution, so pixel art and text stay sharp at any window size.

const COLOR_TEXT := PixelUI.COLOR_TEXT
const COLOR_GOLD := PixelUI.COLOR_GOLD
const COLOR_MUTED := PixelUI.COLOR_MUTED
const COLOR_INK := PixelUI.COLOR_INK
const COLOR_DEEP := PixelUI.COLOR_DEEP
const COLOR_ALERT := PixelUI.COLOR_ALERT
const COLOR_SWIM := PixelUI.COLOR_SWIM
const COLOR_SHADOW := PixelUI.COLOR_SHADOW

## Heart explosion: flash and shake, then burst into pixel shards.
const HEART_FLASH_TIME: float = 0.45
const HEART_FX_END: float = 0.55
const SHARD_GRAVITY: float = 220.0
## A won trick stays put, is gathered into a pile and then pushed over to the winner.
const SWEEP_DELAY: float = 0.7
const SWEEP_GATHER_TIME: float = 0.2
const SWEEP_PUSH_TIME: float = 0.45
const SWEEP_END: float = SWEEP_DELAY + SWEEP_GATHER_TIME + SWEEP_PUSH_TIME
## Card size on arrival, relative to the size on the table.
const SWEEP_ARRIVAL_SCALE: float = 0.55

const SPRITES := "res://assets/sprites/"
## Third-party card art (see CREDITS.md). In both sets the files are named card_<id>.png.
## Pixel Plebes is CC BY-ND 4.0: it must stay unmodified and credited.
const PIXEL_CARDS := "res://assets/third_party/pixel_plebes/"
const PIXEL_CARD_ART := Vector2(80, 112)
const PIXEL_CREDIT_LINES: Array[String] = ["Karten: Pixel Plebes von Greebles", "CC BY-ND 4.0"]
const CLASSIC_CARDS := "res://assets/third_party/kenney_cards/"
const CLASSIC_CARD_ART := Vector2(80, 108.6)
const HAND_SCALE: float = 0.9
const TRICK_SCALE: float = 0.56
## Ellipse of the card centres in the table middle, flattened at the top and bottom: there the
## player panel needs the height, while the side cards only need to clear each other.
const TRICK_RADIUS := Vector2(102, 68)
const TRICK_LIMIT_Y: float = 40.0
const TRICK_OFFSET_Y: float = 12.0
const TABLE_ART := Vector2(400, 240)
const TABLE_SCALE: float = 0.84
const PANEL_SIZE := Vector2(66, 46)
const SEAT_RADIUS := Vector2(228, 85)
const HEART_SIZE: float = 12.0
## Below this width (design units) the portrait layout is used.
const NARROW_WIDTH: float = 560.0
const NARROW_SEAT_RADIUS_Y: float = 110.0
const NARROW_TRICK_RADIUS := Vector2(53, 66)
const NARROW_TRICK_LIMIT_Y: float = 41.0
const NARROW_HAND_SCALE: float = 0.78
const NARROW_TRICK_SCALE: float = 0.55

## Set by the main scene.
var net: Net
var game := TableModel.new()

var _font: FontFile
var _cards: Array[Texture2D] = []
## Chosen in the start menu; the table is rebuilt for every game, so it is read once.
var _classic_cards: bool = false
var _card_art := PIXEL_CARD_ART
var _table_tex: Texture2D
var _heart_tex: Texture2D
var _heart_empty_tex: Texture2D
var _heart_flash_tex: Texture2D
var _dealer_tex: Texture2D
var _buttons: Array[Dictionary] = []
var _button_kind: String = ""
var _hover := Vector2(-1, -1)
var _hand_hits: Array[Dictionary] = []
var _button_hits: Array[Dictionary] = []
## While hearts explode, panels show the old lives/status instead of the real ones.
var _shown_lives: Dictionary = {}
var _shown_out: Dictionary = {}
var _heart_anims: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _fx_rng := RandomNumberGenerator.new()
## The trick on its way to the winner, with the winner's card last; empty when nothing moves.
var _sweep: Array[Dictionary] = []
var _sweep_winner: int = -1
var _sweep_time: float = 0.0
## Created once the game is over and the last round has been shown.
var _celebration: Celebration


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	resized.connect(queue_redraw)
	_fx_rng.randomize()
	_font = PixelUI.font()
	_classic_cards = ClientProfile.classic_cards()
	_card_art = CLASSIC_CARD_ART if _classic_cards else PIXEL_CARD_ART
	var card_dir := CLASSIC_CARDS if _classic_cards else PIXEL_CARDS
	for id in Card.CARD_COUNT:
		_cards.append(load(card_dir + "card_%02d.png" % id))
	_table_tex = load(SPRITES + "table/table.png")
	_heart_tex = PixelUI.ui("heart")
	_heart_empty_tex = PixelUI.ui("heart_empty")
	_heart_flash_tex = PixelUI.ui("heart_flash")
	_dealer_tex = PixelUI.ui("dealer")


# ------------------------------------------------------- server messages


func apply_snapshot(snapshot: Dictionary) -> void:
	var was_held := game.hold != ""
	game.apply(snapshot)
	if game.hold != "" and not was_held:
		_start_sweep()
	if game.phase == Game.Phase.GAME_OVER and game.hold == "" and _celebration == null:
		_celebrate()
	_buttons.clear()
	_button_kind = ""
	if game.is_my_turn():
		if game.phase == Game.Phase.BIDDING:
			_button_kind = "bid"
			for bid in game.card_count + 1:
				_buttons.append({"label": str(bid), "value": bid, "enabled": bid in game.allowed_bids})
		elif game.phase == Game.Phase.CHOOSING_DIRECTION:
			_button_kind = "direction"
			_buttons = [{"label": "Rauf", "value": 1}, {"label": "Runter", "value": 0}]
	queue_redraw()


## The round ended: keep the old lives on the panels, then let the lost hearts explode.
func handle_event(event: Dictionary) -> void:
	if event.get("kind") != "round_end" or game.players.is_empty():
		return
	var losses: Array[Dictionary] = []
	for entry in event["losses"]:
		losses.append({"seat": int(entry["seat"]), "from": int(entry["from"]), "to": int(entry["to"]), "out": bool(entry["out"])})
	for loss in losses:
		_shown_lives[loss["seat"]] = loss["from"]
		if loss["out"]:
			_shown_out[loss["seat"]] = false
	_explode_hearts(losses)


func _celebrate() -> void:
	_celebration = Celebration.new()
	for seat in game.winners:
		_celebration.winner_names.append(game.player_name(seat))
	add_child(_celebration)


func _status_message() -> String:
	var me := game.my_seat
	if game.hold == "trick":
		return "%s gewinnt den Stich" % game.player_name(game.winner)
	if game.hold == "round":
		return _round_summary()
	match game.phase:
		Game.Phase.CHOOSING_DIRECTION:
			return "Du gibst: Karten rauf oder runter?" if game.dealer == me else "%s wählt die Richtung" % game.player_name(game.dealer)
		Game.Phase.BIDDING:
			return "Wie viele Stiche machst du?" if game.turn == me else "%s überlegt ..." % game.player_name(game.turn)
		Game.Phase.PLAYING:
			return "Du bist dran: Karte wählen" if game.turn == me else "%s ist dran" % game.player_name(game.turn)
	var names: Array[String] = []
	for seat in game.winners:
		names.append(game.player_name(seat))
	return "Gewonnen: %s" % ", ".join(names)


func _round_summary() -> String:
	var lost: Array[String] = []
	for entry in game.summary:
		if entry["bid"] != entry["tricks"]:
			lost.append(game.player_name(entry["seat"]) + (" (raus)" if entry["out"] else ""))
	if lost.is_empty():
		return "Alle richtig, niemand verliert ein Leben"
	return "Leben verloren: " + ", ".join(lost)


func _explode_hearts(losses: Array[Dictionary]) -> void:
	# after the last trick has reached its winner
	await get_tree().create_timer(SWEEP_END).timeout
	for loss in losses:
		# index -1: the player had no heart left (swimming) and is eliminated
		_heart_anims.append({"seat": loss["seat"], "index": loss["from"] - 1, "to": loss["to"], "out": loss["out"], "t": 0.0, "burst": false})
	while not _heart_anims.is_empty() or not _particles.is_empty():
		await get_tree().process_frame
	_shown_lives.clear()
	_shown_out.clear()
	queue_redraw()


func _start_sweep() -> void:
	_sweep = game.trick.duplicate()
	_sweep_winner = game.winner
	_sweep_time = 0.0
	for i in _sweep.size():
		if _sweep[i]["seat"] == _sweep_winner:
			_sweep.append(_sweep.pop_at(i))
			break


func _process(delta: float) -> void:
	if not _sweep.is_empty():
		_sweep_time += delta
		if _sweep_time >= SWEEP_END:
			_sweep.clear()
		queue_redraw()
	if _heart_anims.is_empty() and _particles.is_empty():
		return
	var running: Array[Dictionary] = []
	for anim in _heart_anims:
		anim["t"] += delta
		if not anim["burst"] and anim["t"] >= HEART_FLASH_TIME:
			anim["burst"] = true
			_burst(anim)
		if anim["t"] < HEART_FX_END:
			running.append(anim)
		else:
			_shown_lives[anim["seat"]] = anim["to"]
			_shown_out.erase(anim["seat"])
	_heart_anims = running
	var alive: Array[Dictionary] = []
	for p in _particles:
		p["t"] += delta
		if p["t"] < p["life"]:
			p["vel"].y += SHARD_GRAVITY * delta
			p["pos"] += p["vel"] * delta
			alive.append(p)
	_particles = alive
	queue_redraw()


func _burst(anim: Dictionary) -> void:
	var rect := _panel_rect(anim["seat"])
	var big: bool = anim["index"] < 0
	var center := rect.get_center() if big else _heart_rect(rect.position, anim["index"]).get_center()
	var colors: Array[Color] = [COLOR_ALERT, COLOR_ALERT, COLOR_GOLD, COLOR_GOLD, COLOR_INK, COLOR_DEEP]
	for i in 44 if big else 28:
		var angle := _fx_rng.randf() * TAU
		var speed := _fx_rng.randf_range(45.0, 170.0 if big else 150.0)
		_particles.append({
			"pos": center,
			"vel": Vector2(cos(angle), sin(angle)) * speed - Vector2(0.0, 30.0),
			"t": 0.0,
			"life": _fx_rng.randf_range(0.5, 1.0),
			"size": _fx_rng.randi_range(2, 5),
			"color": colors[_fx_rng.randi() % colors.size()],
			"flash": false,
		})
	_particles.append({"pos": center, "vel": Vector2.ZERO, "t": 0.0, "life": 0.24, "size": 0, "color": COLOR_GOLD, "flash": true})


# --------------------------------------------------------------- layout


func _table_center() -> Vector2:
	var y := (_hand_top() - 40.0) / 2.0 + 3.0
	if _is_narrow():
		y = maxf(y, 40.0 + PANEL_SIZE.y / 2.0 + NARROW_SEAT_RADIUS_Y)
	return Vector2(size.x / 2.0, y)


## Top edge of the player's hand; messages and buttons are stacked above it.
func _hand_top() -> float:
	var bottom_strip := PANEL_SIZE.y + 12.0 if _is_narrow() else 0.0
	return size.y - bottom_strip - _card_art.y * _hand_scale() - 6.0


## Seats are shown rotated so that the own seat is always at the bottom.
func _view_index(seat: int) -> int:
	var count := game.players.size()
	return posmod(seat - maxi(game.my_seat, 0), count)


func _seat_angle(seat: int) -> float:
	return deg_to_rad(90.0 - _view_index(seat) * 360.0 / game.players.size())


## Narrow (portrait phone) views are too small for the wide landscape ellipses; the seats then
## hug the screen width and use the spare height instead.
func _hand_scale() -> float:	return NARROW_HAND_SCALE if _is_narrow() else HAND_SCALE


func _trick_scale() -> float:
	return NARROW_TRICK_SCALE if _is_narrow() else TRICK_SCALE


func _is_narrow() -> bool:
	return size.x < NARROW_WIDTH


func _seat_radius() -> Vector2:
	if _is_narrow():
		# the side seats sit at 30 degrees, their panels 4 units from the screen edges
		var side_x := (size.x - PANEL_SIZE.x) / 2.0 - 4.0
		return Vector2(maxf(side_x / cos(PI / 6.0), 60.0), NARROW_SEAT_RADIUS_Y)
	return SEAT_RADIUS


func _trick_radius() -> Vector2:
	return NARROW_TRICK_RADIUS if _is_narrow() else TRICK_RADIUS


func _seat_pos(seat: int) -> Vector2:
	var angle := _seat_angle(seat)
	var radius := _seat_radius()
	return _table_center() + Vector2(cos(angle) * radius.x, sin(angle) * radius.y)


## Where a seat's card lands in the middle of the table.
func _trick_card_pos(seat: int, card_size: Vector2) -> Vector2:
	var angle := _seat_angle(seat)
	var radius := _trick_radius()
	var limit := NARROW_TRICK_LIMIT_Y if _is_narrow() else TRICK_LIMIT_Y
	var offset := Vector2(cos(angle) * radius.x, clampf(sin(angle) * radius.y, -limit, limit))
	var center := _table_center() + offset + Vector2(0.0, 0.0 if _is_narrow() else TRICK_OFFSET_Y)
	return (center - card_size / 2.0).round()


func _panel_rect(seat: int) -> Rect2:
	if _view_index(seat) == 0:
		return Rect2(Vector2(8, size.y - PANEL_SIZE.y - 8), PANEL_SIZE)
	return Rect2((_seat_pos(seat) - PANEL_SIZE / 2.0).round(), PANEL_SIZE)


func _heart_rect(origin: Vector2, index: int) -> Rect2:
	return Rect2(origin + Vector2(8 + index * (HEART_SIZE + 1), 17), Vector2(HEART_SIZE, HEART_SIZE))


# ---------------------------------------------------------------- input


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = (event as InputEventMouseMotion).position
		queue_redraw()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
			return
		_hover = button.position
		if _accepting_card():
			for hit in _hand_hits:
				if (hit["rect"] as Rect2).has_point(button.position):
					net.send({"t": "card", "id": hit["id"]})
					return
		for hit in _button_hits:
			if hit["enabled"] and (hit["rect"] as Rect2).has_point(button.position):
				if _button_kind == "bid":
					net.send({"t": "bid", "bid": hit["value"]})
				elif _button_kind == "direction":
					net.send({"t": "direction", "up": hit["value"] == 1})
				_buttons.clear()
				queue_redraw()
				return


func _accepting_card() -> bool:
	return game.is_my_turn() and game.phase == Game.Phase.PLAYING


# -------------------------------------------------------------- drawing


func _draw() -> void:
	_hand_hits.clear()
	_button_hits.clear()
	PixelUI.scene(self, size)
	if game.players.is_empty():
		return
	_draw_table()
	_draw_header()
	for seat in game.players.size():
		_draw_panel(seat, _panel_rect(seat))
	# a finished trick is drawn by _draw_sweep() and must not reappear once it has been taken
	if game.hold == "":
		for entry in game.trick:
			var card_size := _card_art * _trick_scale()
			draw_texture_rect(_cards[(entry["card"] as Card).id], Rect2(_trick_card_pos(entry["seat"], card_size), card_size), false)
	_draw_hand()
	_draw_buttons()
	_draw_sweep()
	# during the celebration the banner names the winners; the line below would give them away early
	if _celebration == null:
		var message := _status_message()
		var message_width := PixelUI.text_width(message, PixelUI.FONT_NORMAL)
		PixelUI.backdrop(self, Rect2((size.x - message_width) / 2.0, _hand_top() - 51.0, message_width, 15.0))
		_text(Vector2(0, _hand_top() - 40.0), message, PixelUI.FONT_NORMAL, COLOR_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if not _classic_cards:
		_draw_credit()
	_draw_particles()


func _draw_sweep() -> void:
	if _sweep.is_empty():
		return
	var card_size := _card_art * _trick_scale()
	var gather := smoothstep(0.0, 1.0, (_sweep_time - SWEEP_DELAY) / SWEEP_GATHER_TIME)
	var push := smoothstep(0.0, 1.0, (_sweep_time - SWEEP_DELAY - SWEEP_GATHER_TIME) / SWEEP_PUSH_TIME)
	var pile := _table_center() + Vector2(0.0, 0.0 if _is_narrow() else TRICK_OFFSET_Y)
	var target := _panel_rect(_sweep_winner).get_center()
	var drawn_size := card_size * lerpf(1.0, SWEEP_ARRIVAL_SCALE, push)
	var tint := Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.75, 1.0, push))
	for i in _sweep.size():
		var start := _trick_card_pos(_sweep[i]["seat"], card_size) + card_size / 2.0
		# a slight fan, so the pile still reads as several cards
		var fan := Vector2((i - (_sweep.size() - 1) / 2.0) * 3.0, 0.0)
		var center := start.lerp(pile + fan, gather).lerp(target + fan, push)
		draw_texture_rect(_cards[(_sweep[i]["card"] as Card).id], Rect2((center - drawn_size / 2.0).round(), drawn_size), false, tint)


func _draw_credit() -> void:
	var credit_width := 0.0
	for line in PIXEL_CREDIT_LINES:
		credit_width = maxf(credit_width, PixelUI.text_width(line, PixelUI.FONT_TINY))
	PixelUI.backdrop(self, Rect2(size.x - 8.0 - credit_width, size.y - 6.0 - (PIXEL_CREDIT_LINES.size() - 1) * 10.0 - 9.0, credit_width, PIXEL_CREDIT_LINES.size() * 10.0 + 1.0))
	for i in PIXEL_CREDIT_LINES.size():
		var line_y := size.y - 6.0 - (PIXEL_CREDIT_LINES.size() - 1 - i) * 10.0
		_text(Vector2(0, line_y), PIXEL_CREDIT_LINES[i], PixelUI.FONT_TINY, COLOR_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 8.0)


func _draw_table() -> void:
	var table_size := TABLE_ART * TABLE_SCALE
	if _is_narrow():
		table_size = Vector2(minf(table_size.x, size.x - 16.0), table_size.y * NARROW_SEAT_RADIUS_Y / SEAT_RADIUS.y)
	draw_texture_rect(_table_tex, Rect2((_table_center() - table_size / 2.0).round(), table_size), false)


func _draw_header() -> void:
	var dir := ""
	if game.round_number > 1:
		dir = ", rauf" if game.direction > 0 else ", runter"
	_text(Vector2(10, 16), "Runde %d: %d Karten%s" % [game.round_number, game.card_count, dir], PixelUI.FONT_NORMAL, COLOR_TEXT)
	if game.my_seat < 0:
		_text(Vector2(10, 30), "Du schaust zu", PixelUI.FONT_SMALL, COLOR_GOLD)


func _text(pos: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, shadow: bool = true) -> void:
	PixelUI.text(self, pos, text, font_size, color, align, width, shadow, _font)


func _draw_panel(seat: int, rect: Rect2) -> void:
	var player := game.players[seat]
	var out: bool = _shown_out.get(seat, player.eliminated)
	var lives: int = _shown_lives.get(seat, player.lives)
	var active := game.phase != Game.Phase.GAME_OVER and game.hold == "" and game.turn == seat
	var kind := "panel_out" if out else ("panel_active" if active else "panel")
	PixelUI.ninepatch(self, PixelUI.ui(kind), rect)
	var origin := rect.position
	# long names are set smaller so that they stay inside the panel
	var name_width := rect.size.x - 12.0
	var name_size := PixelUI.FONT_NORMAL
	while name_size > 8 and PixelUI.text_width(player.display_name, name_size) > name_width:
		name_size -= 1
	_text(origin + Vector2(8, 14), player.display_name, name_size, COLOR_INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	if game.dealer == seat and not out:
		draw_texture_rect(_dealer_tex, Rect2(rect.end.x - 18, origin.y + 16, 14, 14), false)
	if out:
		_text(origin + Vector2(8, 29), "RAUS", PixelUI.FONT_NORMAL, COLOR_ALERT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
		return
	if lives == 0:
		_text(origin + Vector2(8, 29), "SWIM", PixelUI.FONT_NORMAL, COLOR_SWIM, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)
	else:
		for i in Rules.START_LIVES:
			var heart_rect := _heart_rect(origin, i)
			var anim := _heart_anim_at(seat, i)
			if anim.is_empty():
				draw_texture_rect(_heart_tex if i < lives else _heart_empty_tex, heart_rect, false)
			else:
				_draw_losing_heart(heart_rect, anim)
	var bid_text := str(player.bid) if player.bid >= 0 else "-"
	_text(origin + Vector2(8, 41), "%d von %s" % [player.tricks, bid_text], PixelUI.FONT_SMALL, COLOR_DEEP, HORIZONTAL_ALIGNMENT_LEFT, -1.0, false)


func _heart_anim_at(seat: int, index: int) -> Dictionary:
	for anim in _heart_anims:
		if anim["seat"] == seat and anim["index"] == index:
			return anim
	return {}


## Before the burst the heart swells, shakes and flashes white; afterwards only the empty slot is left.
func _draw_losing_heart(rect: Rect2, anim: Dictionary) -> void:
	if anim["burst"]:
		draw_texture_rect(_heart_empty_tex, rect, false)
		return
	var t: float = anim["t"]
	var grow := t / HEART_FLASH_TIME * 4.0
	var shake := Vector2(roundf(sin(t * 90.0) * 1.5), 0.0)
	var tex := _heart_flash_tex if int(t / 0.07) % 2 == 1 else _heart_tex
	draw_texture_rect(tex, Rect2(rect.position + shake - Vector2(grow, grow) / 2.0, rect.size + Vector2(grow, grow)), false)


func _draw_particles() -> void:
	for p in _particles:
		var fade := clampf((p["life"] - p["t"]) / (p["life"] * 0.4), 0.0, 1.0)
		var color: Color = p["color"]
		color.a = fade
		var pos: Vector2 = (p["pos"] as Vector2).round()
		if p["flash"]:
			var arm: float = 4.0 + p["t"] / p["life"] * 16.0
			draw_rect(Rect2(pos - Vector2(arm, 2.0), Vector2(arm * 2.0, 4.0)), color)
			draw_rect(Rect2(pos - Vector2(2.0, arm), Vector2(4.0, arm * 2.0)), color)
			draw_rect(Rect2(pos - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(COLOR_TEXT, color.a))
		else:
			var s: float = p["size"]
			draw_rect(Rect2(pos - Vector2(s, s) / 2.0, Vector2(s, s)), color)


func _draw_hand() -> void:
	if game.my_seat < 0 or game.hold == "round" or game.phase == Game.Phase.GAME_OVER:
		return
	var hand: Array[Card] = game.hand.duplicate()
	hand.sort_custom(func(a: Card, b: Card) -> bool: return a.id < b.id)
	var card_size := _card_art * _hand_scale()
	var gap := 8.0
	var total := hand.size() * (card_size.x + gap) - gap
	var x := (size.x - total) / 2.0
	for card in hand:
		var rect := Rect2(Vector2(x, _hand_top()), card_size).abs()
		var hovered := _accepting_card() and rect.has_point(_hover)
		if hovered:
			rect.position.y -= 10.0
		draw_texture_rect(_cards[card.id], rect, false)
		if hovered:
			draw_rect(rect.grow(1.0), COLOR_GOLD, false, 2.0)
		_hand_hits.append({"rect": rect, "id": card.id})
		x += card_size.x + gap


func _draw_buttons() -> void:
	if _buttons.is_empty():
		return
	var width := 30.0 if _button_kind == "bid" else 70.0
	var height := 22.0
	var gap := 6.0
	var total := _buttons.size() * (width + gap) - gap
	var x := (size.x - total) / 2.0
	for option in _buttons:
		var enabled: bool = option.get("enabled", true)
		var rect := Rect2(x, _hand_top() - 10.0 - height, width, height)
		var hovered := enabled and rect.has_point(_hover)
		var kind := "button_hover" if hovered else ("button" if enabled else "button_disabled")
		PixelUI.ninepatch(self, PixelUI.ui(kind), rect)
		var text_color := COLOR_SHADOW if hovered else (COLOR_TEXT if enabled else COLOR_MUTED)
		_text(Vector2(rect.position.x, rect.position.y + 16), option["label"], PixelUI.FONT_NORMAL, text_color, HORIZONTAL_ALIGNMENT_CENTER, width, not hovered)
		_button_hits.append({"rect": rect, "value": option["value"], "enabled": enabled})
		x += width + gap
