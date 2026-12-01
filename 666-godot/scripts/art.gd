extends RefCounted
## Every texture, font and frame the game draws comes from here.
## Files under res://art/ are named by role (card_pact.png, portrait_1.png, ...), so a
## hand-drawn replacement only needs the same file name. Sources and licenses: CREDITS.md.

const YELLOW := Color("#ffd400")
const PURPLE := Color("#8a4dff")
const RED := Color("#ff2e2e")
const INK := Color("#120d12")
const BONE := Color("#ece3d0")

## Wood, darkening and lamp light baked into one image (tools/bake_table.py).
const TABLE := preload("res://art/table/table_lit.jpg")
const CIRCLE := preload("res://art/table/summoning_circle.png")

const FRAME_PANEL := preload("res://art/ui/frame_panel.png")
const FRAME_BUTTON := preload("res://art/ui/frame_button.png")
const FRAME_CARD := preload("res://art/ui/frame_card.png")
const FRAME_CARD_BACK := preload("res://art/ui/frame_card_back.png")
const FRAME_TOOLTIP := preload("res://art/ui/frame_tooltip.png")
const FRAME_SELECT := preload("res://art/ui/frame_select.png")
const FRAME_SELECT_THIN := preload("res://art/ui/frame_select_thin.png")
const FRAME_SLOT := preload("res://art/ui/frame_slot.png")

const ICONS := {
	"basic": preload("res://art/icons/card_basic.png"),
	"smash": preload("res://art/icons/card_smash.png"),
	"shield": preload("res://art/icons/card_shield.png"),
	"gamble": preload("res://art/icons/card_gamble.png"),
	"reroll": preload("res://art/icons/card_reroll.png"),
	"pact": preload("res://art/icons/card_pact.png"),
}
const SIGIL := preload("res://art/icons/sigil.png")
const DEMON_HORNS := preload("res://art/icons/demon_horns.png")
const PORTRAITS := [
	preload("res://art/icons/portrait_0.png"),
	preload("res://art/icons/portrait_1.png"),
	preload("res://art/icons/portrait_2.png"),
]

const DIE_WHITE := [null,
	preload("res://art/dice/white_1.png"), preload("res://art/dice/white_2.png"),
	preload("res://art/dice/white_3.png"), preload("res://art/dice/white_4.png"),
	preload("res://art/dice/white_5.png"), preload("res://art/dice/white_6.png")]
const DIE_RED := [null,
	preload("res://art/dice/red_1.png"), preload("res://art/dice/red_2.png"),
	preload("res://art/dice/red_3.png"), preload("res://art/dice/red_4.png"),
	preload("res://art/dice/red_5.png"), preload("res://art/dice/red_6.png")]
const DEMON_BLANK := preload("res://art/dice/demon_blank.png")
const LOCK := preload("res://art/dice/lock.png")

const FX_LIGHT := preload("res://art/fx/light.png")
const FX_STAR := preload("res://art/fx/star.png")
const FX_RING := preload("res://art/fx/ring.png")

const _FONT_FILES := {
	"title": ["res://art/fonts/Cinzel-Bold.ttf", 0],   # static file: MSDF breaks on the variable one
	"ui": ["res://art/fonts/Barlow-SemiBold.ttf", 0],
	"body": ["res://art/fonts/Barlow-Medium.ttf", 0],
	"num": ["res://art/fonts/BarlowCondensed-Bold.ttf", 0],
	"cond": ["res://art/fonts/BarlowCondensed-SemiBold.ttf", 0],
}
# Barlow and Cinzel have no arrow glyph (→). DejaVu covers it, and its line metrics are
# smaller than Barlow's, so the fallback never makes a line taller.
const _SYMBOLS := "res://art/fonts/DejaVuSans-Bold.ttf"

static var _fonts := {}
static var _boxes := {}


## "title" Cinzel, "ui" Barlow SemiBold, "body" Barlow Medium, "num" Barlow Condensed Bold,
## "cond" Barlow Condensed SemiBold. Arrows (→) come from the DejaVu fallback.
static func font(role: String) -> Font:
	if _fonts.has(role):
		return _fonts[role]
	var spec: Array = _FONT_FILES[role]
	var fv := FontVariation.new()
	fv.base_font = load(spec[0])
	if int(spec[1]) > 0:
		fv.variation_opentype = {"wght": int(spec[1])}
	fv.fallbacks = [load(_SYMBOLS)]
	_fonts[role] = fv
	return fv


## A 9-slice StyleBoxTexture over one of the Kenney frames, tinted by `tint`.
static func box(tex: Texture2D, margin: float, content: float, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.set_texture_margin_all(margin)
	sb.set_content_margin_all(content)
	sb.modulate_color = tint
	return sb


## Shared, cached frame for drawing inside _draw() (cards, dice highlights).
static func cached_box(key: String, tex: Texture2D, margin: float, tint: Color) -> StyleBoxTexture:
	var k := "%s|%s" % [key, tint.to_html()]
	if not _boxes.has(k):
		if _boxes.size() > 256:
			_boxes.clear()
		_boxes[k] = box(tex, margin, 0.0, tint)
	return _boxes[k]


static func card_color(kind: String) -> Color:
	if kind == "basic":
		return YELLOW
	if kind == "dual":
		return PURPLE
	return RED


static func die(value: int, locked: bool) -> Texture2D:
	var v := clampi(value, 1, 6)
	return DIE_RED[v] if locked else DIE_WHITE[v]


static func additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m
