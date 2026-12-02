extends Control
## 666 — a satanic turn-based sabotage game with cards and dice.
## Player 0 is the human (bottom), players 1 and 2 are bots (top-left, top-right).
##
## Human input — every click has to carry information:
##   • drag a hand card onto a highlighted target, or click the card and then the target;
##   • a card with exactly one sensible target plays on a single click;
##   • one click on a market card draws it;
##   • clicking another card switches the selection; clicking the card again, empty
##     space, right-click or Esc cancels;
##   • no confirmation dialogs: SHIELD fires by itself, and when a rival curses you the
##     game only asks which die drops if the choice actually changes the result.
## Cards and dice are passive views — all board input goes through _input/_gui_input here.
##
## Command-line user args: `-- --autoplay --fast` runs a bot-only game (for testing).

const CardView = preload("res://scripts/card_view.gd")
const DieView = preload("res://scripts/die_view.gd")
const BotAI = preload("res://scripts/bot_ai.gd")
const Art = preload("res://scripts/art.gd")
const Sfx = preload("res://scripts/sfx.gd")

signal human_input(data: Dictionary)
signal turn_started(p: int)
signal hand_revealed

## Seat 0 is the big panel at the bottom left, seats 1 and 2 are at the top. With one
## player, seats 1 and 2 are bots; in hot seat, seats 0..player_count-1 are people.
static var player_count: int = 1   # static, so PLAY AGAIN (a scene reload) keeps the choice
var names: Array = ["YOU", "RIVAL 1", "RIVAL 2"]
const NAME_COLORS := ["#ffd400", "#b388ff", "#ff6b6b"]
const DEMON_FACES := [-3, -2, -1, 1, 2, 3]
const DECK_POS := Vector2(340, 222)
const MARKET_POS := [Vector2(480, 222), Vector2(592, 222), Vector2(704, 222)]
const DISCARD_POS := Vector2(850, 222)
const DEMON_POS := Vector2(1000, 250)
const PLAY_POS := Vector2(575, 150)
const HAND_Y := 560.0
const CARD_SIZE := Vector2(100, 140)
const PANEL_RECTS := [Rect2(30, 470, 290, 230), Rect2(30, 20, 400, 175), Rect2(850, 20, 400, 175)]
const BOT_HAND_SCALE := 0.42
const BOT_HAND_OFFSET := Vector2(270, 62)
# Player 1's panel shows card backs too while someone else has the screen (hot seat).
const P0_HAND_OFFSET := Vector2(170, 146)
const P0_HAND_SCALE := 0.36
const TONE_UP := Color("#46e08a")
const TONE_DOWN := Color("#ff8a3d")
const TONE_RANDOM := Color("#ffd400")
const TONE_DISCARD := Color("#d8d8e0")
const DRAG_START := 10.0
const GHOST_OFFSET := Vector2(16, 12)   # drag ghost sits beside the cursor, not over the target
const GHOST_SCALE := 0.62
const TOAST_Y := 434.0

# ---------------------------------------------------------------- state
var dice: Array = [[3, 3, 3], [3, 3, 3], [3, 3, 3]]
var hands: Array = [[], [], []]
var deck: Array = []
var discard: Array = []
var market: Array = [null, null, null]
var current: int = -1
var actions_left: int = 0
var game_over: bool = false
var turn_active: bool = false
var started: bool = false
## "" = nothing to do for the human, "turn" = human picks an action,
## "defend" = human picks which die drops, "busy" = input accepted, waiting for the game.
var mode: String = ""
var next_id: int = 0
var autoplay: bool = false
var test_mode: bool = false
var forced_rolls: Array = []   # tests: queued results for the demonic die / rerolls
var pulse_t: float = 0.0
var turn_number: int = 0

# ---------------------------------------------------------------- human input state
var sel_idx: int = -1          # selected hand card
var sel_stage: int = 0         # DUAL: 0 = pick your die, 1 = pick a rival
var sel_die: int = -1          # DUAL: die chosen in stage 0
var targets: Array = []        # [{kind: die|player|discard, o, d, params, tone, preview}]
var hover_target: int = -1
var hover_hand: int = -1
var hover_market: int = -1
var press_idx: int = -1        # hand card under a pressed mouse button (click or drag)
var press_pos: Vector2 = Vector2.ZERO
var dragging: bool = false
var drag_ghost = null
var mouse_pos: Vector2 = Vector2(-1000, -1000)
var _last_hover_mouse: Vector2 = Vector2(-1000, -1000)

# ---------------------------------------------------------------- ui
var fx: Control
var sfx
var circle_rect: TextureRect
var panels: Array = []
var panel_styles: Array = []   # StyleBoxFlat used only for the colored glow under a panel
var panel_frames: Array = []   # StyleBoxTexture (Kenney frame) tinted by the panel state
var action_labels: Array = []
var info_labels: Array = []
var tgt_labels: Array = []
var die_views: Array = [[], [], []]
var hand_roots: Array = [null, null, null]
var hand_views: Array = []
var market_views: Array = []
var deck_view
var discard_view
var discard_hl: Panel
var deck_label: Label
var discard_label: Label
var demon_die
var status_label: Label
var hint_label: Label
var log_label: RichTextLabel
var toast_label: Label
var toast_tween: Tween
var info_box: PanelContainer
var info_label: Label
var rules_overlay: Control    # rules or credits
var back_button: Button
var title_overlay: Control
var win_overlay: Control
var pass_overlay: Control      # hot seat: covers the table between two people's turns
var bottom_root: Control       # the face-up hand at the bottom of the table
var name_labels: Array = []
## Seat whose hand lies face up at the bottom; -1 while it has to stay hidden (hot seat).
var viewer: int = 0
## Seat choosing which of its dice drops (defend mode), -1 otherwise.
var defending: int = -1


func _ready() -> void:
	randomize()
	build_ui()
	if test_mode:
		player_count = 1   # tests opt into hot seat themselves
		return
	var args: PackedStringArray = OS.get_cmdline_user_args()
	autoplay = args.has("--autoplay")
	if args.has("--fast"):
		Engine.time_scale = 12.0
	if args.has("--shots"):
		_take_shots()
	if autoplay:
		started = true
		_apply_players()
		start_game()
	else:
		show_title()


func _process(delta: float) -> void:
	pulse_t += delta
	circle_rect.rotation += delta * 0.03
	_update_hover()
	if dragging and is_instance_valid(drag_ghost):
		drag_ghost.position = mouse_pos + GHOST_OFFSET
	var k := minf(1.0, delta * 16.0)
	for i in hand_views.size():
		var hv = hand_views[i]
		var lift := 0.0
		if i == sel_idx:
			lift = 26.0
		elif i == hover_hand and mode == "turn" and not dragging:
			lift = 16.0
		hv.position.y = _ease_to(hv.position.y, HAND_Y - lift, k)
	for i in 3:
		var mv = market_views[i]
		var ml := 8.0 if (i == hover_market and mode == "turn" and _viewer_hand().size() < 5) else 0.0
		mv.position.y = _ease_to(mv.position.y, MARKET_POS[i].y - ml, k)
	_update_panels()
	if discard_hl.visible:
		var hot := _valid_hover() and String(targets[hover_target].kind) == "discard"
		discard_hl.modulate.a = 1.0 if hot else 0.55 + 0.2 * sin(pulse_t * 2.5)


const PANEL_IDLE := Color(0.62, 0.5, 0.52)


## Eases toward a whole-pixel target and lands exactly on it, so a resting card never
## sits on a half pixel (that blurs its frame and text).
func _ease_to(from: float, to: float, k: float) -> float:
	var v := lerpf(from, to, k)
	return to if absf(v - to) < 0.5 else v


func _update_panels() -> void:
	for p in 3:
		var sb: StyleBoxFlat = panel_styles[p]
		var fr: StyleBoxTexture = panel_frames[p]
		var ti := _player_target(p)
		var col := PANEL_IDLE
		if ti >= 0:
			col = targets[ti].tone
			var hot := ti == hover_target
			sb.shadow_color = Color(col, 0.35 if hot else 0.12 + 0.08 * sin(pulse_t * 2.5))
			sb.shadow_size = 16 if hot else 10
		elif p == defending and mode == "defend":
			col = TONE_DOWN
			sb.shadow_color = Color(TONE_DOWN, 0.2 + 0.1 * sin(pulse_t * 2.5))
			sb.shadow_size = 14
		elif p == current and turn_active:
			col = Art.RED
			sb.shadow_color = Color(1, 0.1, 0.1, 0.14 + 0.06 * sin(pulse_t * 2.0))
			sb.shadow_size = 12
		else:
			sb.shadow_size = 0
		if fr.modulate_color != col:
			fr.modulate_color = col


# ================================================================= UI BUILD

func build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	sfx = Sfx.new()
	add_child(sfx)
	_build_table()

	var title := _label("SeiSeiSeis!", 40, Art.RED, "title")
	title.position = Vector2(440, 24)
	title.size = Vector2(400, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_shadow(title)
	add_child(title)

	var rules_btn := _button("RULES", 14)
	rules_btn.position = Vector2(538, 98)
	rules_btn.pressed.connect(show_rules)
	add_child(rules_btn)
	var restart_btn := _button("RESTART", 14)
	restart_btn.position = Vector2(636, 98)
	restart_btn.pressed.connect(_restart_after_click)
	add_child(restart_btn)

	for p in 3:
		_build_panel(p)

	deck_label = _pile_label("DECK", DECK_POS)
	var ml := _label("MARKET", 13, Color(1, 1, 1, 0.55), "cond")
	ml.position = Vector2(480, 200)
	ml.size = Vector2(324, 18)
	ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(ml)
	discard_label = _pile_label("DISCARD", DISCARD_POS)

	deck_view = CardView.new()
	deck_view.face_up = false
	deck_view.position = DECK_POS
	add_child(deck_view)

	for i in 3:
		var mv = CardView.new()
		mv.position = MARKET_POS[i]
		mv.base_y = MARKET_POS[i].y
		mv.visible = false
		add_child(mv)
		market_views.append(mv)

	discard_view = CardView.new()
	discard_view.position = DISCARD_POS
	discard_view.visible = false
	add_child(discard_view)

	discard_hl = Panel.new()
	discard_hl.position = DISCARD_POS - Vector2(6, 6)
	discard_hl.size = CARD_SIZE + Vector2(12, 12)
	discard_hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	discard_hl.add_theme_stylebox_override("panel", Art.box(Art.FRAME_SELECT_THIN, 10, 0, TONE_DISCARD))
	discard_hl.visible = false
	add_child(discard_hl)

	demon_die = DieView.new()
	demon_die.setup(70.0)
	demon_die.demonic = true
	demon_die.value = 0
	demon_die.position = DEMON_POS
	add_child(demon_die)
	var dl := _label("DEMONIC DIE", 13, Color(1, 1, 1, 0.55), "cond")
	dl.position = DEMON_POS + Vector2(-25, 82)
	dl.size = Vector2(120, 18)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(dl)
	var df := _label("−3 −2 −1 +1 +2 +3", 12, Color(1, 1, 1, 0.38), "cond")
	df.position = DEMON_POS + Vector2(-25, 99)
	df.size = Vector2(120, 16)
	df.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(df)

	status_label = _label("", 20, Color.WHITE, "cond")
	status_label.position = Vector2(330, 374)
	status_label.size = Vector2(620, 28)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.clip_text = true
	status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	status_label.add_theme_constant_override("outline_size", 5)
	add_child(status_label)
	hint_label = _label("", 13, Color(1, 1, 1, 0.55), "body")
	hint_label.position = Vector2(330, 404)
	hint_label.size = Vector2(620, 18)
	hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint_label.add_theme_constant_override("outline_size", 4)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.clip_text = true
	add_child(hint_label)

	bottom_root = Control.new()
	bottom_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_root)

	var lp := Panel.new()
	lp.position = Vector2(960, 395)
	lp.size = Vector2(290, 305)
	lp.add_theme_stylebox_override("panel", Art.box(Art.FRAME_PANEL, 20, 0, PANEL_IDLE))
	add_child(lp)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.position = Vector2(20, 18)
	log_label.size = Vector2(252, 270)
	log_label.add_theme_font_override("normal_font", Art.font("body"))
	log_label.add_theme_font_size_override("normal_font_size", 13)
	log_label.add_theme_color_override("default_color", Color(1, 1, 1, 0.82))
	lp.add_child(log_label)

	fx = Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx)
	toast_label = _label("", 26, Art.YELLOW, "num")
	toast_label.position = Vector2(290, TOAST_Y)
	toast_label.size = Vector2(700, 36)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	toast_label.add_theme_constant_override("outline_size", 7)
	toast_label.modulate.a = 0.0
	fx.add_child(toast_label)

	info_box = PanelContainer.new()
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_theme_stylebox_override("panel", Art.box(Art.FRAME_TOOLTIP, 6, 12, Art.RED))
	info_label = _label("", 14, Color(1, 1, 1, 0.94), "body")
	info_box.add_child(info_label)
	info_box.visible = false
	fx.add_child(info_box)


func _build_panel(p: int) -> void:
	var r: Rect2 = PANEL_RECTS[p]
	var pn := Panel.new()
	pn.position = r.position
	pn.size = r.size
	pn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# glow under the frame (only its shadow is visible), then the tinted Kenney frame
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(12)
	var glow := Panel.new()
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.show_behind_parent = true
	glow.add_theme_stylebox_override("panel", sb)
	pn.add_child(glow)
	var fr := Art.box(Art.FRAME_PANEL, 20, 0, PANEL_IDLE)
	pn.add_theme_stylebox_override("panel", fr)
	add_child(pn)
	panels.append(pn)
	panel_styles.append(sb)
	panel_frames.append(fr)

	var por := TextureRect.new()
	por.texture = Art.PORTRAITS[p]
	por.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	por.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	por.position = Vector2(18, 14)
	por.size = Vector2(34, 34)
	por.modulate = Color(NAME_COLORS[p])
	por.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pn.add_child(por)
	var nl := _label(names[p], 24, Color(NAME_COLORS[p]), "title")
	nl.position = Vector2(58, 14)
	pn.add_child(nl)
	name_labels.append(nl)
	var al := _label("", 15, Color("#ff6b6b"), "cond")
	al.position = Vector2(r.size.x - 162, 20)
	al.size = Vector2(142, 20)
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pn.add_child(al)
	action_labels.append(al)
	var tl := _label("", 16, TONE_DOWN, "num")
	tl.position = Vector2(r.size.x - 252, 18)
	tl.size = Vector2(232, 22)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pn.add_child(tl)
	tgt_labels.append(tl)

	var ds := 72.0 if p == 0 else 64.0
	var sp := 88.0 if p == 0 else 78.0
	var dy := 62.0 if p == 0 else 56.0
	for d in 3:
		var dv = DieView.new()
		dv.setup(ds)
		dv.owner_idx = p
		dv.die_idx = d
		dv.value = 3
		dv.position = Vector2(20 + d * sp, dy)
		pn.add_child(dv)
		die_views[p].append(dv)

	var il := _label("", 14, Color(1, 1, 1, 0.6), "cond")
	il.position = Vector2(20, 152 if p == 0 else 136)
	il.size = Vector2(r.size.x - 30, 18)
	pn.add_child(il)
	info_labels.append(il)

	var hr := Control.new()
	hr.position = BOT_HAND_OFFSET if p != 0 else P0_HAND_OFFSET
	hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pn.add_child(hr)
	hand_roots[p] = hr


func _pile_label(txt: String, pos: Vector2) -> Label:
	var l := _label(txt, 13, Color(1, 1, 1, 0.55), "cond")
	l.position = pos + Vector2(0, -22)
	l.size = Vector2(100, 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(l)
	return l


## The table: Poly Haven wood under a warm Kenney light (pre-baked), the summoning circle and the
## empty pile slots. Everything here ignores the mouse, so clicks still reach _gui_input.
func _build_table() -> void:
	var t := TextureRect.new()
	t.texture = Art.TABLE   # one opaque layer: the lamp light is already baked in
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(t)
	circle_rect = TextureRect.new()
	circle_rect.texture = Art.CIRCLE
	circle_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	circle_rect.position = Vector2(370, 60)
	circle_rect.size = Vector2(540, 540)
	circle_rect.pivot_offset = circle_rect.size / 2.0
	circle_rect.modulate = Color(1.0, 0.16, 0.14, 0.30)
	circle_rect.material = Art.additive()
	add_child(circle_rect)
	var slots := Control.new()
	slots.set_anchors_preset(Control.PRESET_FULL_RECT)
	slots.draw.connect(func():
		var sb := Art.cached_box("slot", Art.FRAME_SLOT, 8, Color(1, 0.85, 0.85))
		for pos in [DECK_POS, MARKET_POS[0], MARKET_POS[1], MARKET_POS[2], DISCARD_POS]:
			slots.draw_style_box(sb, Rect2(pos, CARD_SIZE)))
	add_child(slots)
	for c in [t, circle_rect, slots]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Cinzel headings get a drop shadow, not an outline: Cinzel is an MSDF font, and an
## outline makes MSDF draw stray specks around sharp corners (the "N" in "YOU WIN").
func _title_shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)


## role: "" keeps the theme font (Barlow SemiBold); see Art.font for the others.
func _label(txt: String, fs: int, col: Color, role: String = "") -> Label:
	var l := Label.new()
	l.text = txt
	if role != "":
		l.add_theme_font_override("font", Art.font(role))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Buttons never take keyboard focus: otherwise Space/Enter would re-press
## the last clicked button (e.g. RESTART) later in the game.
func _button(txt: String, fs: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): sfx.play("click"))
	b.add_theme_font_size_override("font_size", fs)
	return b


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = Art.font("ui")
	th.default_font_size = 15
	var n := Art.box(Art.FRAME_BUTTON, 6, 0, Color("#ff4a4a"))
	n.content_margin_left = 18
	n.content_margin_right = 18
	n.content_margin_top = 6
	n.content_margin_bottom = 6
	var h := n.duplicate() as StyleBoxTexture
	h.modulate_color = Color("#ffb3a6")
	var pr := n.duplicate() as StyleBoxTexture
	pr.modulate_color = Art.YELLOW
	th.set_stylebox("normal", "Button", n)
	th.set_stylebox("hover", "Button", h)
	th.set_stylebox("pressed", "Button", pr)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_font("font", "Button", Art.font("num"))
	th.set_color("font_color", "Button", Color.WHITE)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Art.YELLOW)
	th.set_font("normal_font", "RichTextLabel", Art.font("body"))
	th.set_font("bold_font", "RichTextLabel", Art.font("ui"))
	return th


# ================================================================= OVERLAYS

func _make_overlay(alpha: float) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.0, 0.01, alpha)
	bg.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(cc)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)
	root.set_meta("vb", vb)
	add_child(root)
	return root


func _centered(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## The sigil with a red Kenney light behind it (title and win screens).
func _sigil_block(s: float) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(s, s)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var light := TextureRect.new()
	light.texture = Art.FX_LIGHT
	light.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	light.position = Vector2(-s * 0.4, -s * 0.4)
	light.size = Vector2(s * 1.8, s * 1.8)
	light.modulate = Color(Art.RED, 0.45)
	light.material = Art.additive()
	box.add_child(light)
	var sig := TextureRect.new()
	sig.texture = Art.SIGIL
	sig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sig.size = Vector2(s, s)
	sig.pivot_offset = sig.size / 2.0
	sig.modulate = Art.RED
	box.add_child(sig)
	for c in [light, sig]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := sig.create_tween().set_loops()
	tw.tween_property(sig, "rotation", TAU, 40.0).from(0.0)
	return box


func show_title() -> void:
	title_overlay = _make_overlay(0.9)
	var vb: VBoxContainer = title_overlay.get_meta("vb")
	vb.add_child(_sigil_block(150))
	var t := _centered(_label("SeiSeiSeis!", 92, Art.RED, "title"))
	_title_shadow(t)
	vb.add_child(t)
	var tw := t.create_tween().set_loops()
	tw.tween_property(t, "modulate", Color(1, 1, 1, 0.7), 1.4)
	tw.tween_property(t, "modulate", Color.WHITE, 1.4)
	vb.add_child(_centered(_label("Get all three dice to 6 before your two rivals.", 19, Color.WHITE, "body")))
	var pc := HBoxContainer.new()
	pc.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_theme_constant_override("separation", 10)
	pc.add_child(_label("PLAYERS", 18, Color(1, 1, 1, 0.7), "cond"))
	var group := ButtonGroup.new()
	for n in [1, 2, 3]:
		var b := _button(str(n), 18)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = n == player_count
		b.pressed.connect(func(): player_count = n)
		pc.add_child(b)
	vb.add_child(pc)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	var play := _button("PLAY", 22)
	play.pressed.connect(_start_from_title)
	hb.add_child(play)
	var rules := _button("RULES", 22)
	rules.pressed.connect(show_rules)
	hb.add_child(rules)
	var credits := _button("CREDITS", 22)
	credits.pressed.connect(show_credits)
	hb.add_child(credits)
	vb.add_child(hb)
	vb.add_child(_centered(_label("Nikita Hancharov & Iván Barbosa", 13, Color(1, 1, 1, 0.45), "cond")))


func _start_from_title() -> void:
	if started:
		return
	started = true
	var ov := title_overlay
	var tw := create_tween()
	tw.tween_property(ov, "modulate:a", 0.0, 0.4)
	tw.tween_callback(ov.queue_free)
	_apply_players()
	start_game()


## Names and seats for the chosen player count; hides the bottom hand in hot seat.
func _apply_players() -> void:
	if not hot_seat():
		names = ["YOU", "RIVAL 1", "RIVAL 2"]
	else:
		names = []
		for p in 3:
			names.append("PLAYER %d" % (p + 1) if p < player_count else "RIVAL")
	for p in name_labels.size():
		name_labels[p].text = names[p]
	set_viewer(-1 if hot_seat() else 0)


## Hot seat: cover the table until the next person takes the mouse, then show their hand.
func _pass_to(p: int) -> void:
	set_viewer(-1)
	pass_overlay = _make_overlay(0.93)
	var vb: VBoxContainer = pass_overlay.get_meta("vb")
	var t := _centered(_label(names[p], 64, Color(NAME_COLORS[p]), "title"))
	_title_shadow(t)
	vb.add_child(t)
	vb.add_child(_centered(_label("Pass the mouse to %s." % names[p], 20, Color.WHITE, "body")))
	var show := _button("SHOW MY HAND", 22)
	show.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	show.pressed.connect(func(): hand_revealed.emit())
	vb.add_child(show)
	await hand_revealed
	if is_instance_valid(pass_overlay):
		pass_overlay.queue_free()
	pass_overlay = null
	set_viewer(p)


func show_rules() -> void:
	_show_text_overlay(RULES_TEXT, Vector2(820, 470))


func show_credits() -> void:
	_show_text_overlay(CREDITS_TEXT, Vector2(620, 0))


## Rules and credits share one overlay: it blocks the board and closes with BACK (or Esc).
func _show_text_overlay(bbcode: String, min_size: Vector2) -> void:
	if is_instance_valid(rules_overlay):
		return
	rules_overlay = _make_overlay(0.95)
	var vb: VBoxContainer = rules_overlay.get_meta("vb")
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_theme_stylebox_override("panel", Art.box(Art.FRAME_PANEL, 20, 30, Color("#c9a0a0")))
	vb.add_child(frame)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.mouse_filter = Control.MOUSE_FILTER_PASS
	rt.custom_minimum_size = min_size
	rt.fit_content = true
	rt.add_theme_font_size_override("normal_font_size", 16)
	rt.add_theme_font_size_override("bold_font_size", 16)
	rt.text = bbcode
	frame.add_child(rt)
	back_button = _button("BACK", 22)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(_close_rules)
	vb.add_child(back_button)

func _close_rules() -> void:
	if is_instance_valid(rules_overlay):
		rules_overlay.queue_free()
	rules_overlay = null


const RULES_TEXT := """[center][color=#ff2e2e][font_size=30]RULES[/font_size][/color][/center]
[color=#ffd400]GOAL[/color]  Be the first to have all three dice on 6.

[color=#ffd400]PLAYERS[/color]  1 player against two bots, or 2–3 players sharing one screen. Between turns the table hides your hand until you press SHOW MY HAND.

[color=#ffd400]SETUP[/color]  Everyone starts with three dice on 3 and three cards. Three cards lie face up: the market.

[color=#ffd400]YOUR TURN[/color]  2 actions, or 3 while you have a locked 6. An action is one of:
    [color=#46e08a]DRAW[/color]: take a market card. Hand limit is 5.
    [color=#46e08a]PLAY[/color]: play a card from your hand.
You must use all your actions. The market refills at the end of the turn.

[color=#ffd400]LOCKED 6[/color]  A die on 6 is locked. Only effect cards can change it. Locking a die gives you a free card.

[color=#ffd400]CARDS[/color]
    [color=#ffd400]BASIC ±1 / ±2[/color]: raise one of your dice, or lower a rival's. The rival picks which die.
    [color=#a77bff]DUAL[/color]: +1 to your die and −1 to a rival.
    [color=#ff4d4d]SMASH[/color]: a rival's locked 6 drops to 5.
    [color=#ff4d4d]REROLL[/color]: roll one of your dice again.
    [color=#ff4d4d]PACT[/color]: roll the demonic die. Plus sets your die to 6, minus to 1.
    [color=#ff4d4d]GAMBLE[/color]: roll the demonic die and add the result to any die.
    [color=#ff4d4d]SHIELD[/color]: blocks an attack on your locked 6. Plays itself and costs no action.
Demonic die: −3 −2 −1 +1 +2 +3. Dice never go below 1 or above 6.

[color=#ffd400]CONTROLS[/color]  Drag a card onto a glowing target, or click the card and then the target. Click a market card to take it. Right-click or Esc cancels."""

const CREDITS_TEXT := """[center][color=#ff2e2e][font_size=30]CREDITS[/font_size][/color]

Game: Nikita Hancharov & Iván Barbosa
Art: Kenney (CC0), Poly Haven (CC0)
Icons: Lorc and Delapouite, game-icons.net (CC BY 3.0)
Fonts: Cinzel, Barlow (SIL OFL), DejaVu Sans[/center]"""


func show_win(w: int) -> void:
	turn_active = false
	mode = ""
	clear_selection()
	_close_rules()
	add_log("\n[color=#ff4040]%s %s[/color]" % [names[w], vb_(w, "wins", "win")])
	set_status("")
	set_hint("")
	if autoplay:
		print("WINNER: %s after %d turns" % [names[w], turn_number])
		get_tree().quit()
		return
	await wait(1.2)
	win_overlay = _make_overlay(0.9)
	win_overlay.modulate.a = 0.0
	var vb: VBoxContainer = win_overlay.get_meta("vb")
	var won := not is_bot(w)   # a person won; in hot seat, any of them
	sfx.play("win" if won else "lose", 1.0 if won else 0.7)   # the same bell, lower when you lose
	vb.add_child(_sigil_block(120))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var d := TextureRect.new()
		d.texture = Art.DIE_RED[6]
		d.custom_minimum_size = Vector2(68, 68)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(d)
	vb.add_child(row)
	var head := "%s WINS" % names[w] if hot_seat() else ("YOU WIN" if won else "YOU LOSE")
	var hl := _centered(_label(head, 44, Art.YELLOW if won else Color.WHITE, "title"))
	_title_shadow(hl)
	vb.add_child(hl)
	if not hot_seat() and not won:
		vb.add_child(_centered(_label("%s wins" % names[w], 20, Color(1, 1, 1, 0.7), "body")))
	var again := _button("PLAY AGAIN", 20)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(_restart_after_click)
	vb.add_child(again)
	var tw := create_tween()
	tw.tween_property(win_overlay, "modulate:a", 1.0, 0.8)


## Debug: save a few screenshots next to the project (used for visual checks).
func _take_shots() -> void:
	for i in 6:
		await get_tree().create_timer(4.0 if i == 0 else 9.0).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://").path_join("../shot_%d.png" % i))


## Buttons play a click; reloading the scene at once would cut it off.
func _restart_after_click() -> void:
	await wait(0.12)
	_restart()


func _restart() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


# ================================================================= GAME FLOW

func build_deck() -> Array:
	var d: Array = []
	for i in 17:
		d.append(mk_card("basic", 1))
	for i in 12:
		d.append(mk_card("basic", 2))
	for i in 11:
		d.append(mk_card("dual", 1))
	for i in 3:
		d.append(mk_card("smash"))
	for i in 3:
		d.append(mk_card("shield"))
	for i in 2:
		d.append(mk_card("gamble"))
	d.append(mk_card("reroll"))
	for i in 3:
		d.append(mk_card("pact"))
	return d


func mk_card(kind: String, value: int = 0) -> Dictionary:
	next_id += 1
	return {"id": next_id, "kind": kind, "value": value}


func start_game() -> void:
	game_over = false
	turn_number = 0
	dice = [[3, 3, 3], [3, 3, 3], [3, 3, 3]]
	hands = [[], [], []]
	discard = []
	market = [null, null, null]
	deck = build_deck()
	deck.shuffle()
	refresh_all()
	set_status("Rolling for first turn")
	var first: int = await roll_for_first()
	for p in 3:
		for d in 3:
			dice[p][d] = 3
			die_views[p][d].set_value(3)
			die_views[p][d].punch()
	await wait(0.5)
	set_status("")
	for i in 3:
		await deal_to_market(i)
	for r in 3:
		for p in 3:
			await deal_to_hand(p)
	await game_loop(first)


func roll_for_first() -> int:
	var contenders: Array = [0, 1, 2]
	while true:
		var vals := {}
		for p in contenders:
			var v := randi_range(1, 6)
			vals[p] = v
			die_views[p][0].roll_to(v, 0.8)
		await wait(0.8)
		sfx.play("die_throw")   # one die for the whole table: three at once is just noise
		await wait(0.2)
		var best := 0
		for p in contenders:
			add_log("%s %s %d" % [pn(p), vb_(p, "rolls", "roll"), vals[p]])
			best = maxi(best, vals[p])
		var top: Array = []
		for p in contenders:
			if vals[p] == best:
				top.append(p)
		if top.size() == 1:
			add_log("%s %s first" % [pn(top[0]), vb_(top[0], "goes", "go")])
			await wait(0.6)
			return top[0]
		add_log("Tie, rolling again")
		contenders = top
		await wait(0.5)
	return 0


func game_loop(first: int) -> void:
	current = first
	while not game_over:
		await run_turn(current)
		if game_over:
			break
		if autoplay and turn_number > 400:
			print("STALEMATE after %d turns" % turn_number)
			get_tree().quit()
			return
		current = (current + 1) % 3


func run_turn(p: int) -> void:
	current = p
	turn_number += 1
	turn_active = true
	var bonus := has_six(p)
	actions_left = 3 if bonus else 2
	turn_started.emit(p)
	add_log("\n[color=#777]Turn %d:[/color] %s%s" % [turn_number, pn(p), "  [color=#ff4040]+1 action[/color]" if bonus else ""])
	update_labels()
	if not is_bot(p):
		if hot_seat():
			await _pass_to(p)
		toast("YOUR TURN")
	await wait(0.25)
	while actions_left > 0 and not game_over:
		if not can_act(p):
			add_log("%s %s no moves left" % [pn(p), vb_(p, "has", "have")])
			break
		if is_bot(p):
			await bot_action(p)
		else:
			await human_action()
		if game_over:
			break
		actions_left -= 1
		update_labels()
	turn_active = false
	update_labels()
	if hot_seat() and not is_bot(p):
		set_viewer(-1)   # the next person must not see this hand
	if game_over:
		return
	set_status("")
	set_hint("")
	await refill_market()
	await wait(0.15)


func can_act(p: int) -> bool:
	for c in hands[p]:
		if String(c.kind) != "shield":
			return true
	if hands[p].size() < 5:
		for m in market:
			if m != null:
				return true
	return false


# ---------------------------------------------------------------- bots

func bot_action(p: int) -> void:
	set_status("%s's turn" % names[p])
	set_hint("")
	await wait(randf_range(0.45, 0.85))
	var act: Dictionary = BotAI.choose(p, dice, hands[p], market)
	match String(act.get("type", "")):
		"draw":
			await do_draw(p, act.slot)
		"play":
			await play_card(p, hands[p][act.idx], act.params)


# ================================================================= HUMAN INPUT

## One human action: the input handlers below validate everything and emit
## exactly one finished action (draw or a fully targeted play).
func human_action() -> void:
	clear_selection()
	mode = "turn"
	update_prompt()
	var data: Dictionary = await human_input
	mode = ""
	clear_selection()
	set_status("")
	set_hint("")
	match String(data.type):
		"draw":
			await do_draw(current, data.slot)
		"play":
			await play_card(current, data.card, data.params)


## Someone cursed a person: that person picks which die drops, but only if it matters.
## In hot seat the attacker's hand is hidden while the defender has the mouse.
func human_defend(attacker: int, o: int, cands: Array, n: int) -> int:
	var distinct := {}
	for x in cands:
		distinct[dice[o][x]] = true
	if distinct.size() == 1:
		return cands[0]   # every option gives the same result: no question needed
	var keep := viewer
	if hot_seat() and viewer != o:
		set_viewer(-1)
	clear_selection()
	for x in cands:
		var v: int = dice[o][x]
		targets.append(_t_die(o, x, {"die": x}, TONE_DOWN, "%d→%d" % [v, maxi(1, v - n)]))
	defending = o
	mode = "defend"
	_refresh_target_visuals()
	if hot_seat():
		set_status("%s plays −%d on %s. %s picks the die that drops." % [names[attacker], n, names[o], names[o]])
	else:
		set_status("%s plays −%d on you. Pick the die that drops." % [names[attacker], n])
	set_hint("")
	var r: Dictionary = await human_input
	mode = ""
	defending = -1
	clear_selection()
	set_status("")
	set_hint("")
	if viewer != keep:
		set_viewer(keep)
	return int(r.die)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		mouse_pos = (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		if press_idx >= 0 and not dragging and mouse_pos.distance_to(press_pos) > DRAG_START:
			_begin_drag()
		return
	var cancel := false
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		cancel = true
	var ke := event as InputEventKey
	if ke and ke.pressed and not ke.echo:
		match ke.keycode:
			KEY_ESCAPE:
				cancel = true
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if is_instance_valid(pass_overlay) and not is_instance_valid(rules_overlay):
					hand_revealed.emit()
					get_viewport().set_input_as_handled()
				elif is_instance_valid(rules_overlay):
					_close_rules()
					get_viewport().set_input_as_handled()
				elif is_instance_valid(title_overlay) and not started:
					_start_from_title()
					get_viewport().set_input_as_handled()
				elif is_instance_valid(win_overlay):
					_restart()
	if cancel:
		if is_instance_valid(rules_overlay):
			_close_rules()
			get_viewport().set_input_as_handled()
		elif mode == "turn" and (sel_idx >= 0 or dragging or press_idx >= 0):
			cancel_selection()
			get_viewport().set_input_as_handled()


## Left clicks that reach the board (overlays, buttons and the log consume their own).
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	mouse_pos = mb.position
	if mb.pressed:
		_on_press(mb.position)
	else:
		_on_release(mb.position)


func _on_press(pos: Vector2) -> void:
	if _board_blocked():
		return
	if mode == "defend":
		var t := target_at(pos)
		if t >= 0:
			mode = "busy"
			call_deferred("_emit_input", {"type": "defend", "die": int(targets[t].params.die)})
		else:
			toast("Pick one of the glowing dice.")
			sfx.play("error")
		return
	if mode != "turn":
		return
	var h := hand_at(pos)
	if h >= 0:
		press_idx = h
		press_pos = pos
		return
	if sel_idx >= 0:
		var t := target_at(pos)
		if t >= 0:
			_commit_target(t)
			return
	var m := market_at(pos)
	if m >= 0:
		_try_draw(m)
		return
	if sel_idx >= 0:
		cancel_selection()


func _on_release(pos: Vector2) -> void:
	if press_idx < 0:
		return
	var idx := press_idx
	press_idx = -1
	if mode != "turn":
		_end_drag()
		return
	if dragging:
		_end_drag()
		var t := target_at(pos)
		if t >= 0:
			_commit_target(t)
		elif hand_at(pos) != idx:
			cancel_selection()   # dropped on nothing: snap back
		return
	_click_hand(idx)


func _click_hand(i: int) -> void:
	if i == sel_idx:
		cancel_selection()
		return
	var card: Dictionary = _viewer_hand()[i]
	if String(card.kind) == "shield":
		cancel_selection()
		toast("SHIELD plays itself when someone attacks your 6.")
		sfx.play("error")
		return
	select_card(i)
	if targets.size() == 1 and String(targets[0].kind) != "discard":
		_commit_target(0)   # only one sensible target: no second click needed


func select_card(i: int) -> void:
	sel_idx = i
	sfx.play("select")
	sel_stage = 0
	sel_die = -1
	hover_target = -1
	var card: Dictionary = _viewer_hand()[i]
	targets = compute_targets(card, 0)
	if String(card.kind) == "dual" and targets.size() == 1 and String(targets[0].kind) == "die":
		sel_die = int(targets[0].params.die)   # only one of your dice can take +1
		sel_stage = 1
		targets = compute_targets(card, 1)
	set_selected(i)
	_refresh_target_visuals()
	update_prompt()


func _commit_target(t: int) -> void:
	if t < 0 or t >= targets.size() or sel_idx < 0:
		return
	var card: Dictionary = _viewer_hand()[sel_idx]
	var tg: Dictionary = targets[t]
	if String(card.kind) == "dual" and sel_stage == 0:
		sel_die = int(tg.params.die)
		sel_stage = 1
		hover_target = -1
		targets = compute_targets(card, 1)
		if targets.size() == 1:
			_commit_target(0)
			return
		_refresh_target_visuals()
		update_prompt()
		return
	_emit_action({"type": "play", "card": card, "params": tg.params})


func _try_draw(slot: int) -> void:
	if market[slot] == null:
		return
	if _viewer_hand().size() >= 5:
		toast("Hand is full. Play a card first.")
		sfx.play("error")
		return
	_emit_action({"type": "draw", "slot": slot})


func _emit_action(d: Dictionary) -> void:
	mode = "busy"
	_end_drag()
	call_deferred("_emit_input", d)


func _emit_input(d: Dictionary) -> void:
	human_input.emit(d)


func _begin_drag() -> void:
	if mode != "turn" or press_idx < 0 or press_idx >= _viewer_hand().size():
		return
	var card: Dictionary = _viewer_hand()[press_idx]
	if String(card.kind) == "shield":
		return
	if sel_idx != press_idx or sel_stage != 0:
		select_card(press_idx)
	dragging = true
	drag_ghost = spawn_card(card, true, mouse_pos + GHOST_OFFSET, GHOST_SCALE)
	drag_ghost.modulate.a = 0.9
	hand_views[press_idx].modulate.a = 0.25


func _end_drag() -> void:
	dragging = false
	if is_instance_valid(drag_ghost):
		drag_ghost.queue_free()
	drag_ghost = null
	for hv in hand_views:
		hv.modulate.a = 1.0


func clear_selection() -> void:
	_end_drag()
	press_idx = -1
	sel_idx = -1
	sel_stage = 0
	sel_die = -1
	targets = []
	hover_target = -1
	set_selected(-1)
	_refresh_target_visuals()
	_refresh_interactivity()


func cancel_selection() -> void:
	clear_selection()
	update_prompt()


# ---------------------------------------------------------------- targets

## Every sensible target of a card for the person at the bottom (the viewer). Pointless
## targets (a rival with nothing that can drop, PACT/REROLL on your locked 6, GAMBLE that
## can only hurt you) are left out. A card with no target at all can go on the DISCARD pile.
func compute_targets(card: Dictionary, stage: int = 0) -> Array:
	var res: Array = []
	var me := viewer
	var rivals: Array = []
	for o in 3:
		if o != me:
			rivals.append(o)
	match String(card.kind):
		"basic":
			var n: int = card.value
			for d in 3:
				var v: int = dice[me][d]
				if v < 6:
					res.append(_t_die(me, d, {"mode": "self", "die": d}, TONE_UP, "%d→%d" % [v, mini(6, v + n)]))
			for o in rivals:
				if droppable(o):
					res.append(_t_player(o, {"mode": "rival", "target": o}, TONE_DOWN, "−%d, THEY PICK THE DIE" % n))
		"dual":
			if stage == 0:
				for d in 3:
					var v: int = dice[me][d]
					if v < 6:
						res.append(_t_die(me, d, {"die": d}, TONE_UP, "%d→%d" % [v, v + 1]))
			else:
				for o in rivals:
					if droppable(o):
						res.append(_t_player(o, {"die": sel_die, "target": o}, TONE_DOWN, "−1, THEY PICK THE DIE"))
				if res.is_empty():
					res.append(_t_player(rivals[0], {"die": sel_die, "target": rivals[0]}, TONE_DOWN, "NO DIE CAN DROP"))
		"smash":
			for o in rivals:
				for d in 3:
					if dice[o][d] == 6:
						res.append(_t_die(o, d, {"target": o, "die": d}, TONE_DOWN, "6→5"))
		"reroll":
			for d in 3:
				if dice[me][d] < 6:
					res.append(_t_die(me, d, {"target": me, "die": d}, TONE_RANDOM, "1–6"))
		"pact":
			for d in 3:
				if dice[me][d] < 6:
					res.append(_t_die(me, d, {"target": me, "die": d}, TONE_RANDOM, "1 or 6"))
		"gamble":
			for o in 3:
				for d in 3:
					var v: int = dice[o][d]
					if (o == me and v == 6) or (o != me and v == 1):
						continue
					res.append(_t_die(o, d, {"target": o, "die": d}, TONE_RANDOM, "%d–%d" % [maxi(1, v - 3), mini(6, v + 3)]))
	if res.is_empty() and String(card.kind) != "shield":
		res.append({"kind": "discard", "o": -1, "d": -1, "params": {"dud": true}, "tone": TONE_DISCARD, "preview": ""})
	return res


func _t_die(o: int, d: int, params: Dictionary, tone: Color, preview: String) -> Dictionary:
	return {"kind": "die", "o": o, "d": d, "params": params, "tone": tone, "preview": preview}


func _t_player(o: int, params: Dictionary, tone: Color, preview: String) -> Dictionary:
	return {"kind": "player", "o": o, "d": -1, "params": params, "tone": tone, "preview": preview}


func droppable(o: int) -> bool:
	for v in dice[o]:
		if v > 1 and v < 6:
			return true
	return false


func is_dud(card: Dictionary) -> bool:
	var t := compute_targets(card, 0)
	return t.size() == 1 and String(t[0].kind) == "discard"


func target_at(pos: Vector2) -> int:
	for i in targets.size():
		var t: Dictionary = targets[i]
		if String(t.kind) == "die" and _die_rect(int(t.o), int(t.d)).grow(6.0).has_point(pos):
			return i
	for i in targets.size():
		var t: Dictionary = targets[i]
		if String(t.kind) == "player" and (PANEL_RECTS[int(t.o)] as Rect2).has_point(pos):
			return i
		if String(t.kind) == "discard" and Rect2(DISCARD_POS, CARD_SIZE).grow(10.0).has_point(pos):
			return i
	return -1


func hand_at(pos: Vector2) -> int:
	for i in range(hand_views.size() - 1, -1, -1):
		var hv = hand_views[i]
		if Rect2(Vector2(hv.position.x, HAND_Y - 28.0), CARD_SIZE + Vector2(0, 28)).has_point(pos):
			return i
	return -1


func market_at(pos: Vector2) -> int:
	for i in 3:
		if market[i] != null and Rect2(MARKET_POS[i] - Vector2(0, 10), CARD_SIZE + Vector2(0, 10)).has_point(pos):
			return i
	return -1


func _die_rect(o: int, d: int) -> Rect2:
	var dv = die_views[o][d]
	return Rect2((PANEL_RECTS[o] as Rect2).position + dv.position, dv.size)


func _player_target(p: int) -> int:
	for i in targets.size():
		if String(targets[i].kind) == "player" and int(targets[i].o) == p:
			return i
	return -1


func _valid_hover() -> bool:
	return hover_target >= 0 and hover_target < targets.size()


func _board_blocked() -> bool:
	return is_instance_valid(rules_overlay) or is_instance_valid(title_overlay) or is_instance_valid(win_overlay) \
		or is_instance_valid(pass_overlay)


func _update_hover() -> void:
	var nh := -1
	var nm := -1
	var nt := -1
	if not _board_blocked():
		nh = hand_at(mouse_pos)
		if nh < 0:
			nm = market_at(mouse_pos)
		if (mode == "turn" or mode == "defend") and not targets.is_empty():
			nt = target_at(mouse_pos)
	var moved := mouse_pos != _last_hover_mouse
	_last_hover_mouse = mouse_pos
	if moved and (mode == "turn" or mode == "defend") and not dragging:
		if (nh >= 0 and nh != hover_hand) or (nm >= 0 and nm != hover_market):
			sfx.play("hover")
		if nt >= 0 and nt != hover_target:
			sfx.play("hover", 1.2)
	hover_hand = nh
	hover_market = nm
	if nt != hover_target:
		hover_target = nt
		_refresh_target_visuals()
	_update_info_box()
	_update_cursor()


## The cursor tells what a click would do, so the player never has to click to find out.
func _update_cursor() -> void:
	var cur := Control.CURSOR_ARROW
	if hover_target >= 0:
		cur = Control.CURSOR_POINTING_HAND
	elif mode == "turn" and not dragging:
		if hover_hand >= 0 and hover_hand < _viewer_hand().size():
			var shield: bool = String(_viewer_hand()[hover_hand].kind) == "shield"
			cur = Control.CURSOR_FORBIDDEN if shield else Control.CURSOR_POINTING_HAND
		elif hover_market >= 0:
			cur = Control.CURSOR_FORBIDDEN if _viewer_hand().size() >= 5 else Control.CURSOR_POINTING_HAND
	if mouse_default_cursor_shape != cur:
		mouse_default_cursor_shape = cur


## Push the target list into the views: highlight, tone and hover preview.
func _refresh_target_visuals() -> void:
	for o in 3:
		for d in 3:
			var dv = die_views[o][d]
			dv.selectable = false
			dv.hover = false
			dv.preview = ""
		tgt_labels[o].text = ""
	var has_discard := false
	for i in targets.size():
		var t: Dictionary = targets[i]
		match String(t.kind):
			"die":
				var dv = die_views[int(t.o)][int(t.d)]
				dv.tone = t.tone
				dv.selectable = true
				dv.hover = i == hover_target
				dv.preview = String(t.preview)
			"player":
				var tl: Label = tgt_labels[int(t.o)]
				tl.text = String(t.preview)
				tl.add_theme_color_override("font_color", t.tone)
			"discard":
				has_discard = true
	discard_hl.visible = has_discard


## Dim what can't be used right now, so the player doesn't have to click to find out.
func _refresh_interactivity() -> void:
	var my_turn := mode == "turn"
	var full: bool = _viewer_hand().size() >= 5
	for i in 3:
		market_views[i].dim = my_turn and full
	for i in hand_views.size():
		var dimmed := false
		if my_turn and i < _viewer_hand().size():
			var c: Dictionary = _viewer_hand()[i]
			dimmed = String(c.kind) == "shield" or is_dud(c)
		hand_views[i].dim = dimmed


func _update_info_box() -> void:
	var card = null
	var anchor := Vector2.ZERO
	if not dragging:
		if hover_hand >= 0 and hover_hand < _viewer_hand().size() and hover_hand < hand_views.size():
			card = _viewer_hand()[hover_hand]
			anchor = Vector2(hand_views[hover_hand].position.x + 50.0, HAND_Y - 34.0)
		elif hover_market >= 0 and market[hover_market] != null:
			card = market[hover_market]
			anchor = Vector2(MARKET_POS[hover_market].x + 50.0, MARKET_POS[hover_market].y - 14.0)
	if card == null:
		info_box.visible = false
		return
	var txt := card_desc(card)
	if info_label.text != txt:
		info_label.text = txt
		info_box.reset_size()
	var sz: Vector2 = info_box.get_combined_minimum_size()
	info_box.size = sz
	info_box.position = Vector2(clampf(anchor.x - sz.x / 2.0, 330.0, 950.0 - sz.x), anchor.y - sz.y)
	info_box.visible = true


func update_prompt() -> void:
	if mode == "turn":
		if sel_idx < 0:
			var acts := "%d action%s left" % [actions_left, "" if actions_left == 1 else "s"]
			if _viewer_hand().size() >= 5:
				set_status("Your turn: %s. Hand is full, play a card." % acts)
			else:
				set_status("Your turn: %s" % acts)
			set_hint("Drag a card onto a glowing target. Click a market card to take it.")
		else:
			set_status(_sel_prompt())
			set_hint("Right-click or Esc to cancel.")
	_refresh_interactivity()


func _sel_prompt() -> String:
	var card: Dictionary = _viewer_hand()[sel_idx]
	if targets.size() == 1 and String(targets[0].kind) == "discard":
		return "%s has no target. Drop it on the discard pile." % card_name(card)
	match String(card.kind):
		"basic":
			var n: int = card.value
			return "BASIC: +%d to your die, or −%d to a rival" % [n, n]
		"dual":
			if sel_stage == 0:
				return "DUAL: pick your die for +1"
			return "DUAL: pick a rival for −1"
		"smash":
			return "SMASH: pick a rival's locked 6"
		"reroll":
			return "REROLL: pick your die"
		"pact":
			return "PACT: pick your die. Plus makes it 6, minus makes it 1"
		"gamble":
			return "GAMBLE: pick any die. It gets −3 to +3"
	return ""


# ================================================================= CARD RESOLUTION

func play_card(p: int, card: Dictionary, params: Dictionary) -> void:
	var idx: int = hands[p].find(card)
	if idx < 0:
		return
	var from := hand_slot(p, idx, hands[p].size())
	if p == viewer and idx < hand_views.size():
		from.y = hand_views[idx].position.y
	var sc := _hand_zoom(p)
	hands[p].remove_at(idx)
	refresh_hand(p)
	var v = spawn_card(card, true, from, sc)
	await tween_card(v, PLAY_POS, 1.3, 0.3)
	sfx.play("card_place")
	add_log("%s %s %s" % [pn(p), vb_(p, "plays", "play"), card_bb(card)])
	await wait(0.35)
	if params.get("dud", false):
		add_log("  No effect")
	else:
		await resolve(p, card, params)
	sfx.play("deal", 0.85)
	await tween_card(v, DISCARD_POS, 1.0, 0.25)
	v.queue_free()
	discard.append(card)
	update_piles()


func resolve(p: int, card: Dictionary, params: Dictionary) -> void:
	match String(card.kind):
		"basic":
			var n: int = card.value
			if params.mode == "self":
				await change_die(p, params.die, n)
			else:
				await attack(p, params.target, n)
		"dual":
			await change_die(p, params.die, 1)
			if game_over:
				return
			await attack(p, params.target, 1)
		"smash":
			var o: int = params.target
			var d: int = params.die
			if dice[o][d] != 6:
				add_log("  The target is no longer locked")
				return
			if await try_shield(o, p, card):
				return
			await set_die(o, d, 5)
		"reroll":
			var d: int = params.die
			var v: int = forced_rolls.pop_front() if not forced_rolls.is_empty() else randi_range(1, 6)
			await die_views[p][d].roll_to(v, 0.7)
			sfx.play("die_throw")
			await set_die(p, d, v, false)
		"pact":
			var d: int = params.die
			var face: int = await roll_demon()
			await set_die(p, d, 6 if face > 0 else 1)
		"gamble":
			var o: int = params.target
			var d: int = params.die
			if o != p and dice[o][d] == 6:
				if await try_shield(o, p, card):
					return
			var face: int = await roll_demon()
			await set_die(o, d, clampi(dice[o][d] + face, 1, 6))


func change_die(o: int, d: int, delta: int) -> void:
	var nv := clampi(int(dice[o][d]) + delta, 1, 6)
	await set_die(o, d, nv)


## A rival is cursed with −n: they choose which unlocked die (that can still drop) loses it.
func attack(attacker: int, o: int, n: int) -> void:
	var cands: Array = []
	for d in 3:
		var v: int = dice[o][d]
		if v > 1 and v < 6:
			cands.append(d)
	if cands.is_empty():
		add_log("  %s %s no die to drop" % [pn(o), vb_(o, "has", "have")])
		return
	var d: int
	if is_bot(o):
		d = BotAI.choose_defend_die(dice[o], cands, n)
		await wait(0.25)
	else:
		d = await human_defend(attacker, o, cands, n)
	await change_die(o, d, -n)


func set_die(o: int, d: int, v: int, punch: bool = true) -> void:
	var old: int = dice[o][d]
	dice[o][d] = v
	var view = die_views[o][d]
	view.set_value(v)
	if punch:
		view.punch()
	if v != old:
		var txt := ("+%d" % (v - old)) if v > old else str(v - old)
		float_text(die_center(o, d), txt, TONE_UP if v > old else Color("#ff4d4d"))
		sfx.play("die_step", 1.12 if v > old else 0.88)
		add_log("  %s die %d: %d → %d" % [pos_(o), d + 1, old, v])
	else:
		add_log("  %s die %d stays at %d" % [pos_(o), d + 1, v])
	update_labels()
	await wait(0.35)
	if v == 6 and old != 6:
		view.lock_burst()
		sfx.play("lock")
		add_log("  [color=#ff4040]%s %s a 6[/color]" % [names[o], vb_(o, "locks", "lock")])
		if check_win(o):
			return
		await free_card(o)
	elif old == 6 and v != 6:
		add_log("  %s %s a locked 6" % [pn(o), vb_(o, "loses", "lose")])
		sfx.play("smash")
	update_labels()


func check_win(o: int) -> bool:
	for d in 3:
		if dice[o][d] != 6:
			return false
	game_over = true
	show_win(o)
	return true


## SHIELD is used automatically — declining it is almost never right, so no dialog.
func try_shield(o: int, attacker: int, card: Dictionary) -> bool:
	var si := -1
	for i in hands[o].size():
		if String(hands[o][i].kind) == "shield":
			si = i
			break
	if si < 0:
		return false
	var sh: Dictionary = hands[o][si]
	var from := hand_slot(o, si, hands[o].size())
	var sc := _hand_zoom(o)
	hands[o].remove_at(si)
	refresh_hand(o)
	var v = spawn_card(sh, true, from, sc)
	await tween_card(v, PLAY_POS + Vector2(50, 30), 1.3, 0.3)
	add_log("  [color=#ff4040]%s %s %s with SHIELD[/color]" % [names[o], vb_(o, "blocks", "block"), card_name(card)])
	sfx.play("shield")
	toast("BLOCKED" if o == 0 and not hot_seat() and not is_bot(0) else "%s BLOCKS" % names[o])
	await wait(0.6)
	sfx.play("deal", 0.85)
	await tween_card(v, DISCARD_POS, 1.0, 0.25)
	v.queue_free()
	discard.append(sh)
	update_piles()
	return true


func roll_demon() -> int:
	var face: int = forced_rolls.pop_front() if not forced_rolls.is_empty() else DEMON_FACES.pick_random()
	await demon_die.roll_to(face, 0.9)
	sfx.play("die_throw", 0.75)
	add_log("  Demonic die: [color=#ff4040]%+d[/color]" % face)
	await wait(0.3)
	return face


# ================================================================= CARD MOVEMENT

func draw_from_deck():
	if deck.is_empty():
		if discard.is_empty():
			return null
		deck = discard.duplicate()
		discard.clear()
		deck.shuffle()
		add_log("[color=#888]Discard pile shuffled into the deck[/color]")
	var c = deck.pop_back()
	update_piles()
	return c


func do_draw(p: int, slot: int) -> void:
	var c: Dictionary = market[slot]
	market[slot] = null
	refresh_market()
	var n: int = hands[p].size()
	make_room(p, n + 1)
	var sc := _hand_zoom(p)
	var v = spawn_card(c, true, MARKET_POS[slot], 1.0)
	sfx.play("card_slide")
	add_log("%s %s %s" % [pn(p), vb_(p, "takes", "take"), card_bb(c)])
	await tween_card(v, hand_slot(p, n, n + 1), sc, 0.35)
	if p != viewer:
		await flip_card(v)
	v.queue_free()
	hands[p].append(c)
	refresh_hand(p)


func deal_to_hand(p: int) -> bool:
	var c = draw_from_deck()
	if c == null:
		return false
	var n: int = hands[p].size()
	make_room(p, n + 1)
	var sc := _hand_zoom(p)
	var v = spawn_card(c, false, DECK_POS, 1.0)
	sfx.play("deal")
	await tween_card(v, hand_slot(p, n, n + 1), sc, 0.22)
	if p == viewer:
		await flip_card(v)
	v.queue_free()
	hands[p].append(c)
	refresh_hand(p)
	return true


func free_card(o: int) -> void:
	if hands[o].size() >= 5:
		add_log("  Hand is full, no free card")
		return
	if await deal_to_hand(o):
		add_log("  %s %s a free card" % [pn(o), vb_(o, "gets", "get")])
	else:
		add_log("  Deck is empty, no free card")


func deal_to_market(i: int) -> void:
	var c = draw_from_deck()
	if c == null:
		return
	var v = spawn_card(c, false, DECK_POS, 1.0)
	sfx.play("deal")
	await tween_card(v, MARKET_POS[i], 1.0, 0.25)
	await flip_card(v)
	v.queue_free()
	market[i] = c
	refresh_market()


func refill_market() -> void:
	for i in 3:
		if market[i] == null:
			await deal_to_market(i)


func spawn_card(card: Dictionary, face_up: bool, pos: Vector2, sc: float):
	var v = CardView.new()
	v.card = card
	v.face_up = face_up
	v.position = pos
	v.zoom = sc
	fx.add_child(v)
	return v


func tween_card(v, to: Vector2, sc: float, dur: float) -> void:
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(v, "position", to, dur)
	tw.tween_property(v, "zoom", sc, dur)
	tw.tween_property(v, "tilt", 0.0, dur).from(randf_range(-0.12, 0.12))
	await tw.finished


func flip_card(v) -> void:
	var tw := create_tween()
	tw.tween_property(v, "squash", 0.01, 0.1)
	await tw.finished
	v.face_up = not v.face_up
	v.queue_redraw()
	var tw2 := create_tween()
	tw2.tween_property(v, "squash", 1.0, 0.1)
	await tw2.finished


## Where card i of n in a seat's hand lies: along the bottom for the viewer, in the
## panel for a bot (small backs). Seat 0 has no backs; its cards fly into its panel.
func hand_slot(p: int, i: int, n: int) -> Vector2:
	if p == viewer:
		var total := n * 112.0 - 12.0
		return Vector2(640.0 - total / 2.0 + i * 112.0, HAND_Y)
	return PANEL_RECTS[p].position + hand_roots[p].position + Vector2(i * _mini_step(p), 0)


func _hand_zoom(p: int) -> float:
	return 1.0 if p == viewer else _mini_scale(p)


func _mini_scale(p: int) -> float:
	return P0_HAND_SCALE if p == 0 else BOT_HAND_SCALE


func _mini_step(p: int) -> float:
	return 16.0 if p == 0 else 18.0


## The hand shown at the bottom (empty while it is hidden).
func _viewer_hand() -> Array:
	return hands[viewer] if viewer >= 0 else []


## Puts seat v's hand face up at the bottom (-1: nobody's) and redraws every hand.
func set_viewer(v: int) -> void:
	viewer = v
	for c in bottom_root.get_children():
		bottom_root.remove_child(c)
		c.queue_free()
	hand_views = []
	clear_selection()
	for p in 3:
		refresh_hand(p)


func make_room(p: int, n_new: int) -> void:
	if p != viewer:
		return
	for i in hand_views.size():
		var hv = hand_views[i]
		var tw: Tween = hv.create_tween()
		tw.tween_property(hv, "position:x", hand_slot(p, i, n_new).x, 0.2)


func die_center(o: int, d: int) -> Vector2:
	var dv = die_views[o][d]
	return PANEL_RECTS[o].position + dv.position + dv.size / 2.0


# ================================================================= REFRESH

func refresh_all() -> void:
	for p in 3:
		refresh_hand(p)
		for d in 3:
			die_views[p][d].set_value(dice[p][d])
	refresh_market()
	update_piles()
	update_labels()


func refresh_hand(p: int) -> void:
	var mini: Control = hand_roots[p]
	if mini != null:
		for c in mini.get_children():
			mini.remove_child(c)
			c.queue_free()
		if p != viewer:
			for i in hands[p].size():
				var back = CardView.new()
				back.card = hands[p][i]
				back.face_up = false
				back.zoom = _mini_scale(p)
				back.position = Vector2(i * _mini_step(p), 0)
				mini.add_child(back)
	if p == viewer:
		for c in bottom_root.get_children():
			bottom_root.remove_child(c)
			c.queue_free()
		hand_views = []
		var n: int = hands[p].size()
		for i in n:
			var cv = CardView.new()
			cv.card = hands[p][i]
			cv.face_up = true
			cv.position = hand_slot(p, i, n)
			cv.base_y = HAND_Y
			hand_views.append(cv)
			bottom_root.add_child(cv)
	update_labels()


func set_selected(idx: int) -> void:
	for i in hand_views.size():
		hand_views[i].selected = i == idx


func refresh_market() -> void:
	for i in 3:
		var v = market_views[i]
		v.visible = market[i] != null
		if market[i] != null:
			v.card = market[i]
			v.position.y = MARKET_POS[i].y
			v.queue_redraw()


func update_piles() -> void:
	deck_view.visible = not deck.is_empty()
	deck_label.text = "DECK %d" % deck.size()
	discard_view.visible = not discard.is_empty()
	if not discard.is_empty():
		discard_view.card = discard.back()
		discard_view.queue_redraw()
	discard_label.text = "DISCARD %d" % discard.size()


func update_labels() -> void:
	for p in 3:
		action_labels[p].text = ("ACTIONS: %d" % actions_left) if (p == current and turn_active) else ""
		var extra := ("\n" if p == 0 else "      ") + "LOCKED 6: +1 ACTION" if has_six(p) else ""
		info_labels[p].text = "HAND %d/5%s" % [hands[p].size(), extra]


func set_status(t: String) -> void:
	status_label.text = t


func set_hint(t: String) -> void:
	hint_label.text = t


func toast(msg: String) -> void:
	if toast_tween and toast_tween.is_valid():
		toast_tween.kill()
	toast_label.text = msg
	toast_label.modulate.a = 0.0
	toast_label.position.y = TOAST_Y + 10.0
	toast_tween = create_tween().set_parallel(true)
	toast_tween.tween_property(toast_label, "position:y", TOAST_Y, 0.2).set_ease(Tween.EASE_OUT)
	toast_tween.tween_property(toast_label, "modulate:a", 1.0, 0.15)
	toast_tween.chain().tween_interval(1.2)
	toast_tween.chain().tween_property(toast_label, "modulate:a", 0.0, 0.5)


func float_text(pos: Vector2, txt: String, col: Color) -> void:
	var l := _label(txt, 34, col, "num")
	l.position = pos - Vector2(50, 20)
	l.size = Vector2(100, 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	fx.add_child(l)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 50.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func add_log(t: String) -> void:
	log_label.append_text(t + "\n")


## Tween-based wait: bound to this node, so a restart mid-animation simply drops the
## coroutine instead of resuming it on a freed instance.
func wait(t: float) -> void:
	var tw := create_tween()
	tw.tween_interval(t)
	await tw.finished


# ================================================================= HELPERS

func is_bot(p: int) -> bool:
	return autoplay or p >= player_count


## Two or three people share the screen.
func hot_seat() -> bool:
	return player_count > 1 and not autoplay


func has_six(p: int) -> bool:
	return (dice[p] as Array).has(6)


func card_total() -> int:
	var n := deck.size() + discard.size()
	for c in market:
		if c != null:
			n += 1
	for h in hands:
		n += (h as Array).size()
	return n


## Verb that agrees with the player: "RIVAL 1 rolls", but "YOU roll".
func vb_(p: int, third: String, base: String) -> String:
	return base if names[p] == "YOU" else third


## Whose die, for the log: "YOUR die 2" or "RIVAL 1 die 2".
func pos_(p: int) -> String:
	if names[p] == "YOU":
		return "[color=%s]YOUR[/color]" % NAME_COLORS[0]
	return pn(p)


func pn(p: int) -> String:
	return "[color=%s]%s[/color]" % [NAME_COLORS[p], names[p]]


func card_name(c: Dictionary) -> String:
	match String(c.kind):
		"basic":
			return "BASIC ±%d" % int(c.value)
		"dual":
			return "DUAL +1/−1"
	return String(c.kind).to_upper()


func card_bb(c: Dictionary) -> String:
	var col := "#ff4d4d"
	if String(c.kind) == "basic":
		col = "#ffd400"
	elif String(c.kind) == "dual":
		col = "#a77bff"
	return "[color=%s]%s[/color]" % [col, card_name(c)]


func card_desc(c: Dictionary) -> String:
	match String(c.kind):
		"basic":
			var n := int(c.value)
			return "BASIC ±%d\n+%d to one of your dice, or −%d to a rival.\nThe rival picks which die." % [n, n, n]
		"dual":
			return "DUAL\n+1 to one of your dice and −1 to a rival.\nThe rival picks which die."
		"smash":
			return "SMASH\nA rival's locked 6 drops to 5."
		"shield":
			return "SHIELD\nBlocks an attack on your locked 6.\nPlays itself and costs no action."
		"gamble":
			return "GAMBLE\nPick any die, roll the demonic die\nand add the result (−3 to +3)."
		"reroll":
			return "REROLL\nRoll one of your dice again."
		"pact":
			return "PACT\nPick your die and roll the demonic die.\nPlus: it becomes 6. Minus: it becomes 1."
	return ""
