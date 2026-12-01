extends Control
## A d6 (Kenney Boardgame Pack) or the demonic die, with roll / punch / lock animations.
## A locked 6 is the red die plus a lock badge: color and shape both say "locked".
## Passive view: main.gd handles all input and only toggles the highlight state here.

const Art = preload("res://scripts/art.gd")
const DEMON := [-3, -2, -1, 1, 2, 3]

var value: int = 3
var owner_idx: int = 0
var die_idx: int = 0
var demonic: bool = false
# Highlight state. Every change must trigger a redraw: _process only redraws while a
# die is highlighted, so clearing the flag without one left a frozen ring on screen
# (the "dice highlighted outside your turn" bug).
var selectable: bool = false:
	set(v):
		if v != selectable:
			selectable = v
			queue_redraw()
var hover: bool = false:
	set(v):
		if v != hover:
			hover = v
			queue_redraw()
var preview: String = "":
	set(v):
		if v != preview:
			preview = v
			queue_redraw()
var tone: Color = Color("#ffd400"):
	set(v):
		if v != tone:
			tone = v
			queue_redraw()
var burst: float = 0.0
var _t: float = 0.0
## Bumped by every set_value/roll_to: a roll still animating when the die gets a new value
## stops instead of painting its old result over the real one.
var _roll_id: int = 0


func setup(s: float) -> void:
	size = Vector2(s, s)
	custom_minimum_size = size
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	if selectable or burst > 0.0 or (value == 6 and not demonic):
		queue_redraw()


func set_value(v: int) -> void:
	_roll_id += 1
	rotation = 0.0
	value = v
	queue_redraw()


func punch() -> void:
	scale = Vector2(1.35, 1.35)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func lock_burst() -> void:
	burst = 0.01
	var tw := create_tween()
	tw.tween_property(self, "burst", 1.0, 0.7)
	tw.tween_callback(_end_burst)


func _end_burst() -> void:
	burst = 0.0
	queue_redraw()


func roll_to(final: int, dur: float = 0.7) -> void:
	_roll_id += 1
	var id := _roll_id
	var el := 0.0
	while el < dur:
		value = DEMON.pick_random() if demonic else randi_range(1, 6)
		rotation = randf_range(-0.4, 0.4)
		queue_redraw()
		# Tween (bound to this node) instead of a SceneTree timer: if the scene is
		# restarted mid-roll the coroutine dies with the node instead of erroring.
		var tw := create_tween()
		tw.tween_interval(0.06)
		await tw.finished
		if id != _roll_id:
			return   # the die got a new value meanwhile
		el += 0.06
	rotation = 0.0
	value = final
	queue_redraw()
	punch()


func _draw() -> void:
	var s := size.x
	var r := Rect2(Vector2.ZERO, size)
	if demonic:
		_draw_demonic(s, r)
		return
	var locked := value == 6
	if selectable:
		draw_texture_rect(Art.FX_LIGHT, r.grow(s * 0.4), false, Color(tone, 0.3 if hover else 0.14))
	if locked:
		var pulse := 0.5 + 0.5 * sin(_t * 2.0)
		draw_texture_rect(Art.FX_LIGHT, r.grow(s * 0.55), false, Color(Art.RED, 0.2 + 0.1 * pulse))
	var tex := Art.die(value, locked)
	draw_texture_rect(tex, Rect2(Vector2(2, 4), size), false, Color(0, 0, 0, 0.45))
	draw_texture_rect(tex, r, false)
	if locked:
		var lr := Rect2(s * 0.68, -s * 0.16, s * 0.44, s * 0.44)
		draw_texture_rect(Art.LOCK, Rect2(lr.position + Vector2(1.5, 2.0), lr.size), false, Color(0, 0, 0, 0.75))
		draw_texture_rect(Art.LOCK, lr, false, Art.YELLOW)
	if selectable:
		var a := 1.0 if hover else 0.6 + 0.2 * sin(_t * 2.5)
		draw_style_box(Art.cached_box("selt", Art.FRAME_SELECT_THIN, 10, Color(tone, a)), r.grow(7.0 if hover else 5.0))
		if hover and preview != "":
			_badge(preview, s)
	if burst > 0.0:
		var g := s * (0.45 + burst * 1.1)
		var c := r.get_center()
		draw_texture_rect(Art.FX_RING, Rect2(c - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(Art.RED, 1.0 - burst))
		var st := s * (0.3 + burst * 0.9)
		draw_texture_rect(Art.FX_STAR, Rect2(c - Vector2(st, st), Vector2(st, st) * 2.0), false, Color(Art.YELLOW, (1.0 - burst) * 0.85))


## Small "3→5" style label sitting on the top edge of the die.
func _badge(txt: String, s: float) -> void:
	var f := Art.font("num")
	var fs := 16
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 20.0
	var rr := Rect2(Vector2((s - w) / 2.0, -16), Vector2(w, 24))
	draw_style_box(Art.cached_box("badge", Art.FRAME_TOOLTIP, 6, tone), rr)
	var base := rr.position.y + 12.0 + (f.get_ascent(fs) - f.get_descent(fs)) / 2.0
	draw_string(f, Vector2(rr.position.x, base), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color.WHITE)


func _draw_demonic(s: float, r: Rect2) -> void:
	draw_texture_rect(Art.FX_LIGHT, r.grow(s * 0.6), false, Color(Art.RED, 0.22))
	draw_texture_rect(Art.DEMON_HORNS, Rect2(s * 0.16, -s * 0.46, s * 0.68, s * 0.68), false, Art.RED)
	draw_texture_rect(Art.DEMON_BLANK, r.grow(3), false, Art.RED)
	draw_texture_rect(Art.DEMON_BLANK, r, false, Color("#170a0e"))
	var txt := "?" if value == 0 else ("%+d" % value).replace("-", "−")
	var f := Art.font("num")
	var fs := int(s * 0.5)
	var base := s / 2.0 + (f.get_ascent(fs) - f.get_descent(fs)) / 2.0
	draw_string(f, Vector2(0, base), txt, HORIZONTAL_ALIGNMENT_CENTER, s, fs, Art.RED)
