class_name Celebration
extends Control
## End of the game: a firework over the table, then the winners in large letters.
## It runs until the table is removed, which happens Room.OVER_PAUSE seconds after it starts.

const FIREWORK_TIME: float = 3.0
const FADE_TIME: float = 0.5
const POP_TIME: float = 0.4
const LAUNCH_INTERVAL: float = 0.22
## The firework calms down while the winners are shown.
const CALM_LAUNCH_INTERVAL: float = 0.6
const ROCKET_TIME: float = 0.6
const SPARKS_PER_ROCKET: int = 56
const SPARK_GRAVITY: float = 55.0
const SPARK_DRAG: float = 1.8
## Press Start 2P is crisp in steps of 4 design units.
const NAME_SIZE: int = 32
const NAME_SIZE_STEP: int = 4
const HEADLINE := "GEWINNER"
const HEADLINE_SIZE: int = 16
const SPARK_COLORS: Array[Color] = [
	PixelUI.COLOR_GOLD, PixelUI.COLOR_ALERT, PixelUI.COLOR_SWIM, Color("309c63"), Color("8e478c"), PixelUI.COLOR_TEXT,
]

var winner_names: Array[String] = []

var _time: float = 0.0
var _next_launch: float = 0.0
var _rockets: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()


func _process(delta: float) -> void:
	_time += delta
	_next_launch -= delta
	if _next_launch <= 0.0:
		_launch()
		_next_launch = LAUNCH_INTERVAL if _time < FIREWORK_TIME else CALM_LAUNCH_INTERVAL
	var flying: Array[Dictionary] = []
	for rocket in _rockets:
		rocket["t"] += delta
		if rocket["t"] < ROCKET_TIME:
			flying.append(rocket)
		else:
			_explode(rocket)
	_rockets = flying
	var glowing: Array[Dictionary] = []
	for spark in _sparks:
		spark["t"] += delta
		if spark["t"] < spark["life"]:
			spark["vel"] *= exp(-SPARK_DRAG * delta)
			spark["vel"].y += SPARK_GRAVITY * delta
			spark["pos"] += spark["vel"] * delta
			glowing.append(spark)
	_sparks = glowing
	queue_redraw()


func _launch() -> void:
	var x := _rng.randf_range(0.12, 0.88) * size.x
	_rockets.append({
		"from": Vector2(x, size.y),
		"to": Vector2(x + _rng.randf_range(-30.0, 30.0), _rng.randf_range(0.12, 0.5) * size.y),
		"t": 0.0,
		"color": SPARK_COLORS[_rng.randi() % SPARK_COLORS.size()],
	})


func _explode(rocket: Dictionary) -> void:
	for i in SPARKS_PER_ROCKET:
		var angle := _rng.randf() * TAU
		# the square root spreads the sparks evenly over the disc instead of crowding the middle
		var speed := sqrt(_rng.randf()) * 150.0
		_sparks.append({
			"pos": rocket["to"],
			"vel": Vector2(cos(angle), sin(angle)) * speed,
			"t": 0.0,
			"life": _rng.randf_range(0.8, 1.5),
			"size": _rng.randi_range(2, 4),
			"color": rocket["color"] if _rng.randf() < 0.8 else PixelUI.COLOR_TEXT,
		})


# -------------------------------------------------------------- drawing


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(PixelUI.COLOR_SHADOW, 0.65 * minf(_time / FADE_TIME, 1.0)))
	for rocket in _rockets:
		var progress: float = rocket["t"] / ROCKET_TIME
		for i in 4:
			var at := (rocket["from"] as Vector2).lerp(rocket["to"], ease(maxf(progress - i * 0.05, 0.0), 0.5))
			draw_rect(Rect2(at.round(), Vector2(2, 2)), Color(rocket["color"] as Color, 1.0 - i * 0.25))
	for spark in _sparks:
		var fade := 1.0 - smoothstep(0.6, 1.0, spark["t"] / spark["life"])
		var side: float = spark["size"]
		var pos := (spark["pos"] as Vector2).round()
		draw_rect(Rect2((spark["pos"] - spark["vel"] * 0.05).round(), Vector2(side - 1.0, side - 1.0)), Color(spark["color"] as Color, fade * 0.45))
		draw_rect(Rect2(pos, Vector2(side, side)), Color(spark["color"] as Color, fade))
	if _time >= FIREWORK_TIME:
		_draw_winners()


func _draw_winners() -> void:
	var font := PixelUI.title_font()
	var name_size := NAME_SIZE
	for winner in winner_names:
		while name_size > HEADLINE_SIZE and PixelUI.text_width(winner, name_size, font) > size.x - 40.0:
			name_size -= NAME_SIZE_STEP
	var width := PixelUI.text_width(HEADLINE, HEADLINE_SIZE, font)
	for winner in winner_names:
		width = maxf(width, PixelUI.text_width(winner, name_size, font))
	var line := name_size + 10.0
	var box := Vector2(minf(width + 40.0, size.x - 8.0), HEADLINE_SIZE + 34.0 + winner_names.size() * line)
	# pops in with a small overshoot
	var t := minf((_time - FIREWORK_TIME) / POP_TIME, 1.0)
	var pop := 1.0 + 2.7 * pow(t - 1.0, 3.0) + 1.7 * pow(t - 1.0, 2.0)
	draw_set_transform((size / 2.0).round(), 0.0, Vector2(pop, pop))
	var top := roundf(-box.y / 2.0)
	PixelUI.ninepatch(self, PixelUI.ui("panel_active"), Rect2(Vector2(roundf(-box.x / 2.0), top), box))
	PixelUI.text(self, Vector2(-box.x / 2.0, top + 14.0 + HEADLINE_SIZE), HEADLINE, HEADLINE_SIZE, PixelUI.COLOR_DEEP, HORIZONTAL_ALIGNMENT_CENTER, box.x, false, font)
	for i in winner_names.size():
		var pos := Vector2(-box.x / 2.0, top + HEADLINE_SIZE + 24.0 + i * line + name_size)
		for offset in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(2, 2)]:
			draw_string(font, pos + offset, winner_names[i], HORIZONTAL_ALIGNMENT_CENTER, box.x, name_size, PixelUI.COLOR_INK)
		draw_string(font, pos, winner_names[i], HORIZONTAL_ALIGNMENT_CENTER, box.x, name_size, PixelUI.COLOR_GOLD)
	draw_set_transform(Vector2.ZERO)
