class_name PixelUI
extends RefCounted
## Drawing helpers shared by the menu and the table: palette, fonts, 9-slice frames and the scene.
## Layout is in design units; the engine renders at native resolution, so pixel art stays sharp.

const SPRITES := "res://assets/sprites/"
## The frame textures are 6 screen pixels per art pixel; a 6 art-pixel corner is drawn 5 units wide.
const FRAME_MARGIN_SRC: float = 36.0
const FRAME_MARGIN_DST: float = 5.0
const SCENE_ART := Vector2(768, 360)
## Sizes of the body font (Jersey 15).
const FONT_TINY: int = 11
const FONT_SMALL: int = 14
const FONT_NORMAL: int = 15

const COLOR_TEXT := Color("ecece0")
const COLOR_SHADOW := Color("231c2e")
const COLOR_GOLD := Color("ffad3b")
const COLOR_MUTED := Color("9a8fae")
## Text on the paper-coloured panels (same ink and accent colours as the cards).
const COLOR_INK := Color("3b324a")
const COLOR_DEEP := Color("46275c")
const COLOR_ALERT := Color("c93038")
const COLOR_SWIM := Color("3978a8")

static var _textures: Dictionary = {}
static var _font: FontFile
static var _title_font: FontFile


static func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]


static func ui(name: String) -> Texture2D:
	return texture(SPRITES + "ui/%s.png" % name)


static func font() -> FontFile:
	if _font == null:
		_font = _pixel_font("res://assets/fonts/jersey15/Jersey15-Regular.ttf")
	return _font


static func title_font() -> FontFile:
	if _title_font == null:
		_title_font = _pixel_font("res://assets/fonts/pressstart/PressStart2P-Regular.ttf")
	return _title_font


static func _pixel_font(path: String) -> FontFile:
	var loaded: FontFile = load(path)
	loaded.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	loaded.hinting = TextServer.HINTING_NONE
	loaded.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return loaded


static func text_width(text: String, font_size: int, use_font: Font = null) -> float:
	return (use_font if use_font != null else font()).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


static func text(canvas: CanvasItem, pos: Vector2, text_value: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, shadow: bool = true, use_font: Font = null) -> void:
	var f := use_font if use_font != null else font()
	if shadow:
		canvas.draw_string(f, pos + Vector2(1, 1), text_value, align, width, font_size, COLOR_SHADOW)
	canvas.draw_string(f, pos, text_value, align, width, font_size, color)


## Draws a 9-slice texture whose corners keep a fixed on-screen size.
static func ninepatch(canvas: CanvasItem, tex: Texture2D, rect: Rect2) -> void:
	var tex_size := tex.get_size()
	var m_src := FRAME_MARGIN_SRC
	var m_dst := FRAME_MARGIN_DST
	var src_x := [0.0, m_src, tex_size.x - m_src, tex_size.x]
	var src_y := [0.0, m_src, tex_size.y - m_src, tex_size.y]
	var dst_x := [rect.position.x, rect.position.x + m_dst, rect.end.x - m_dst, rect.end.x]
	var dst_y := [rect.position.y, rect.position.y + m_dst, rect.end.y - m_dst, rect.end.y]
	for j in 3:
		for i in 3:
			var src := Rect2(src_x[i], src_y[j], src_x[i + 1] - src_x[i], src_y[j + 1] - src_y[j])
			var dst := Rect2(dst_x[i], dst_y[j], dst_x[i + 1] - dst_x[i], dst_y[j + 1] - dst_y[j])
			canvas.draw_texture_rect_region(tex, dst, src)


## Dark strip behind text that sits on the busy background scene.
static func backdrop(canvas: CanvasItem, rect: Rect2) -> void:
	if rect.size.x > 0.0:
		canvas.draw_rect(rect.grow_individual(4.0, 1.0, 4.0, 1.0), Color(COLOR_SHADOW, 0.78))


## The scene covers the whole window and is cropped evenly on the longer side.
## The castle sits on the left and the sun on the right, so the table in the middle hides little.
static func scene(canvas: CanvasItem, area: Vector2) -> void:
	var scale_factor := maxf(area.x / SCENE_ART.x, area.y / SCENE_ART.y)
	var scene_size := SCENE_ART * scale_factor
	canvas.draw_texture_rect(texture(SPRITES + "table/scene.png"), Rect2(((area - scene_size) / 2.0).round(), scene_size), false)
