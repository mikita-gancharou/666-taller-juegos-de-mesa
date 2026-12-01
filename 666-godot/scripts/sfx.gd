extends Node
## Sound effects from the Kenney audio packs (CC0, see CREDITS.md).
## Actions make a clear sound (a card drawn or played, a die moved or rolled, a block).
## Dealing, hovering and selecting only get short, quiet ticks for feedback.
## Files in res://art/sfx/ are named by role, so a replacement only needs the same name.
## Silent while the game runs sped up (tests, --fast autoplay).

const SOUNDS := {
	"card_slide": [preload("res://art/sfx/card_slide_1.ogg"), preload("res://art/sfx/card_slide_2.ogg"),
		preload("res://art/sfx/card_slide_3.ogg"), preload("res://art/sfx/card_slide_4.ogg")],
	"card_place": [preload("res://art/sfx/card_place_1.ogg"), preload("res://art/sfx/card_place_2.ogg"),
		preload("res://art/sfx/card_place_3.ogg")],
	"die_throw": [preload("res://art/sfx/die_throw_1.ogg"), preload("res://art/sfx/die_throw_2.ogg"),
		preload("res://art/sfx/die_throw_3.ogg")],
	"die_step": [preload("res://art/sfx/die_step_1.ogg"), preload("res://art/sfx/die_step_2.ogg"),
		preload("res://art/sfx/die_step_3.ogg")],
	"lock": [preload("res://art/sfx/lock.ogg")],
	"deal": [preload("res://art/sfx/deal_1.ogg"), preload("res://art/sfx/deal_2.ogg"),
		preload("res://art/sfx/deal_3.ogg")],
	"hover": [preload("res://art/sfx/hover.ogg")],
	"select": [preload("res://art/sfx/select.ogg")],
	"smash": [preload("res://art/sfx/smash.ogg")],
	"shield": [preload("res://art/sfx/shield.ogg")],
	"click": [preload("res://art/sfx/click.ogg")],
	"error": [preload("res://art/sfx/error.ogg")],
	"win": [preload("res://art/sfx/win.ogg")],
	"lose": [preload("res://art/sfx/lose.ogg")],
}
const VOLUME_DB := {
	"card_slide": -9.0, "card_place": -7.0, "die_throw": -5.0, "die_step": -6.0, "lock": -7.0,
	"smash": -4.0, "shield": -6.0, "click": -8.0, "error": -8.0, "win": -4.0, "lose": -4.0,
	"deal": -13.0, "hover": -21.0, "select": -14.0,
}
const NO_PITCH_VARIATION := ["win", "lose"]
## Feedback sounds that can fire in bursts (sweeping over cards, dealing) keep a gap,
## so they stay separate ticks instead of turning into noise.
const MIN_GAP := {"hover": 0.06, "deal": 0.05, "select": 0.05}

var muted := false
var _players: Array = []
var _next := 0
var _last := {}


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Plays one variant of a sound, with a small random pitch shift so repeats don't sound
## mechanical. `pitch` shifts it on purpose (a die going up plays higher).
func play(sound: String, pitch: float = 1.0) -> void:
	if muted or Engine.time_scale > 2.0 or not SOUNDS.has(sound):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if MIN_GAP.has(sound) and now - float(_last.get(sound, -1.0)) < float(MIN_GAP[sound]):
		return
	_last[sound] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = (SOUNDS[sound] as Array).pick_random()
	p.volume_db = VOLUME_DB.get(sound, 0.0)
	p.pitch_scale = pitch if NO_PITCH_VARIATION.has(sound) else pitch * randf_range(0.94, 1.06)
	p.play()
