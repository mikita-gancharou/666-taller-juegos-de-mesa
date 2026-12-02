extends Control
## A card (100x140) drawn from the art in res://art: Kenney frame tinted by the card type,
## game-icons.net icon, Kenney light behind it. Colors follow the pitch: yellow BASIC,
## purple DUAL, red effect cards.
## Passive view: main.gd handles all input (click, drag, hover).
##
## The card is laid out in BASE coordinates and drawn under a transform for `zoom`, `tilt`
## and `squash`. Text is not scaled with the rest: it is drawn at its final pixel size, so a
## card in a bot's hand or one enlarged on the table never shows stretched or clipped letters.

const Art = preload("res://scripts/art.gd")
const BASE := Vector2(100, 140)

var card: Dictionary = {}
var face_up: bool = true
var selected: bool = false:
	set(v):
		if v != selected:
			selected = v
			queue_redraw()
var dim: bool = false:
	set(v):
		if v != dim:
			dim = v
			queue_redraw()
var base_y: float = 0.0
## Card size multiplier (0.42 in a bot's hand, 1.3 when played). Use this, not `scale`.
var zoom: float = 1.0:
	set(v):
		if v != zoom:
			zoom = v
			size = BASE * zoom
			queue_redraw()
## Horizontal squash for the flip animation (1 = face on, near 0 = edge on).
var squash: float = 1.0:
	set(v):
		if v != squash:
			squash = v
			queue_redraw()
## Small rotation around the card center while it flies (tween_card sets it, then eases to 0).
var tilt: float = 0.0:
	set(v):
		if v != tilt:
			tilt = v
			queue_redraw()
var _xf := Transform2D.IDENTITY
var _t: float = 0.0


func _init() -> void:
	size = BASE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if selected:
		_t += delta
		queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, BASE)
	_xf = Transform2D(tilt, Vector2(zoom * squash, zoom), 0.0, size / 2.0) * Transform2D(0.0, -BASE / 2.0)
	draw_set_transform_matrix(_xf)
	if not face_up:
		_draw_back(r)
		return
	var kind := String(card.get("kind", "basic"))
	var val: int = card.get("value", 1)
	var col := Art.card_color(kind)

	draw_style_box(Art.cached_box("card", Art.FRAME_CARD, 10, col), r)
	draw_rect(Rect2(10, 9, BASE.x - 20, 19), col)
	_text(kind.to_upper(), Vector2(BASE.x / 2.0, 18.5), 13, Art.INK if kind == "basic" else Color.WHITE, "title")

	match kind:
		"basic":
			_glow(Vector2(50, 60), 46, col)
			_icon(Art.ICONS.basic, Rect2(10, 34, 44, 44), Art.YELLOW)
			_icon(Art.ICONS.basic, Rect2(46, 46, 44, 44), Art.PURPLE, true)
			_text("±%d" % val, Vector2(50, 102), 26, Color.WHITE)
		"dual":
			draw_colored_polygon(PackedVector2Array([Vector2(10, 92), Vector2(90, 58), Vector2(90, 112), Vector2(10, 112)]), Color(Art.PURPLE, 0.16))
			_glow(Vector2(50, 70), 44, col)
			_icon(Art.ICONS.basic, Rect2(12, 32, 36, 36), Art.PURPLE)
			_text("+1", Vector2(68, 50), 24, Color.WHITE)
			_icon(Art.ICONS.basic, Rect2(54, 70, 36, 36), Art.PURPLE, true)
			_text("−1", Vector2(32, 88), 24, Color.WHITE)
		_:
			_glow(Vector2(50, 62), 46, col)
			_icon(Art.ICONS.get(kind, Art.SIGIL), Rect2(22, 34, 56, 56), col)
			_text(_value(kind), Vector2(50, 102), 20, Color.WHITE)

	_text(_footer(kind), Vector2(50, 123), 11, Color(1, 1, 1, 0.72), "cond")

	if selected:
		var a := 0.75 + 0.2 * sin(_t * 2.5)
		draw_style_box(Art.cached_box("selt", Art.FRAME_SELECT_THIN, 10, Color(Art.YELLOW, a)), r.grow(5))
	if dim:
		draw_rect(r, Color(0, 0, 0, 0.55))


func _draw_back(r: Rect2) -> void:
	draw_style_box(Art.cached_box("back", Art.FRAME_CARD_BACK, 10, Color(Art.RED, 0.85)), r)
	var small := zoom < 0.6   # cards in a bot's hand: the glow and "666" are invisible there
	if not small:
		_glow(Vector2(50, 62), 52, Art.RED)
	# The sigil file points down (title and win screen); on the back it is turned point up,
	# rotated 180° about its centre (50, 62).
	draw_set_transform_matrix(_xf * Transform2D(PI, Vector2(100, 124)))
	draw_texture_rect(Art.SIGIL, Rect2(20, 32, 60, 60), false, Art.RED)
	draw_set_transform_matrix(_xf)
	if not small:
		_text("666", Vector2(50, 112), 16, Art.RED, "title")


func _icon(tex: Texture2D, rect: Rect2, col: Color, flip_v: bool = false) -> void:
	if flip_v:
		draw_set_transform_matrix(_xf * Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2(0, rect.position.y * 2.0 + rect.size.y)))
	draw_texture_rect(tex, rect, false, col)
	if flip_v:
		draw_set_transform_matrix(_xf)


func _glow(c: Vector2, radius: float, col: Color) -> void:
	draw_texture_rect(Art.FX_LIGHT, Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, Color(col, 0.2))


# ---------------------------------------------------------------- helpers

static func _value(kind: String) -> String:
	match kind:
		"smash":
			return "6 → 5"
		"shield":
			return "BLOCK"
		"gamble":
			return "−3 to +3"
		"reroll":
			return "1 to 6"
		"pact":
			return "6 or 1"
	return ""


static func _footer(kind: String) -> String:
	match kind:
		"basic":
			return "YOU OR A RIVAL"
		"dual":
			return "YOU AND A RIVAL"
		"smash":
			return "A RIVAL'S LOCKED 6"
		"shield":
			return "REACTION"
		"gamble":
			return "ANY DIE"
	return "YOUR DIE"


## `c` is the text center in BASE coordinates. The string is rasterized at fs * zoom pixels
## and placed with a transform that only rotates and squashes, never scales, the glyphs.
func _text(txt: String, c: Vector2, fs: int, col: Color, role: String = "num") -> void:
	var px := int(round(fs * zoom))
	if px < 5:
		return   # unreadable at this size anyway (tiny cards in a bot's hand)
	var f := Art.font(role)
	var p: Vector2 = _xf * c
	if tilt == 0.0 and squash == 1.0:
		p = p.round()   # a resting card puts its text on whole pixels
	draw_set_transform_matrix(Transform2D(tilt, Vector2(squash, 1.0), 0.0, p))
	var w := 200.0 * zoom
	var base := roundf((f.get_ascent(px) - f.get_descent(px)) / 2.0)
	draw_string(f, Vector2(-w / 2.0, base), txt, HORIZONTAL_ALIGNMENT_CENTER, w, px, col)
	draw_set_transform_matrix(_xf)
