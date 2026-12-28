extends SceneryTweens
class_name SceneryWeather

# ---------------------------------------------------------------------------
# The effects that live in the 3D background: mist, rain, snow, petals and
# fireflies (GEF), a part of GameState. Up to MAX_EFFECTS at once, each with
# settings that change little by little (GES).
#
# Only what moves an effect is kept here: how far the wind has pushed it, how
# far it has fallen. Where each drop or flake is comes from that and from its
# number: WeatherRenderer works it out. Integers only, like SceneryState.
# ---------------------------------------------------------------------------

const MAX_EFFECTS := 8
const NUMBERS := 64          # a number is generation * 64 + slot
const FULL := 256
const MAX_AMOUNT := 2 * FULL
const MAX_HEIGHT := 4000 * GameBoard.UNIT
const MAX_WIND := 64 * GameBoard.UNIT    # px a frame, either way
const FALL_TURN := 65536     # `fallen`: once through the whole height...
const FALL_TURNS := 64       # ...and it starts again after this many

# What changes little by little
enum Param {
	AMOUNT,             # 256 = as many as usual
	HEIGHT,             # how high above its ground it goes
	WIND_X, WIND_Y,     # per frame: to the right, toward the camera
	RED, GREEN, BLUE,   # its color, 0-255
	COUNT
}

# What a setting of GES changes (ECLNames.WeatherSettings order)
const SETTINGS := [
	[Param.AMOUNT], [Param.HEIGHT], [Param.WIND_X, Param.WIND_Y], [Param.RED, Param.GREEN, Param.BLUE],
]

# How each effect is at first (ECLNames.Weather order). fall: how fast it goes down, per frame
const KINDS := [
	{ "height": 130 * 256, "wind": [64, 0], "color": [199, 219, 235], "fall": 0 },       # MIST
	{ "height": 640 * 256, "wind": [-512, 0], "color": [170, 195, 235], "fall": 3584 },  # RAIN
	{ "height": 640 * 256, "wind": [32, 0], "color": [235, 242, 255], "fall": 256 },     # SNOW
	{ "height": 640 * 256, "wind": [128, 0], "color": [255, 185, 215], "fall": 280 },    # PETALS
	{ "height": 260 * 256, "wind": [0, 0], "color": [217, 255, 115], "fall": 0 },        # FIREFLIES
]

# --- State, per slot ------------------------------------------------------------
var is_used := PackedByteArray()
var generation := PackedInt32Array()
var is_leaving := PackedByteArray()      # gone once there's none left
var kind := PackedInt32Array()           # ECLNames.Weather
var ground := PackedInt32Array()         # how high its ground is
var drift_x := PackedInt64Array()        # how far the wind has pushed it
var drift_y := PackedInt64Array()
var fallen := PackedInt32Array()         # FALL_TURN: once through its height
var age := PackedInt64Array()            # frames
var last_number := 0                     # of the last one added, $WEATHER

# Makes the slots, all free
func _init() -> void:
	for a in [is_used, generation, is_leaving, kind, ground, drift_x, drift_y, fallen, age]:
		a.resize(MAX_EFFECTS)
	make_values(MAX_EFFECTS, Param.COUNT)

# Number of an effect, for scripts
func effect_number(i: int) -> int:
	return generation[i] * NUMBERS + i

# Slot of an effect from its number: -1 if it's gone
func find_effect(number: int) -> int:
	var i := number % NUMBERS
	if number < NUMBERS or i >= MAX_EFFECTS or is_used[i] == 0 or effect_number(i) != number:
		return -1
	return i

# --- Changes (the G instructions) -------------------------------------------------

# GEF: starts an effect. height 0: its usual one
func add(what: int, amount: int, y: int, height: int, frames: int) -> void:
	last_number = 0
	if what < 0 or what >= KINDS.size():
		ScriptReport.error("GEF: unknown effect %d" % what)
		return
	var i := is_used.find(0)
	if i == -1:
		ScriptReport.error("GEF: more than %d effects at once" % MAX_EFFECTS)
		return
	var usual: Dictionary = KINDS[what]
	is_used[i] = 1
	generation[i] += 1
	is_leaving[i] = 0
	kind[i] = what
	ground[i] = y
	drift_x[i] = 0
	drift_y[i] = 0
	fallen[i] = 0
	age[i] = 0
	reset_values(i, [0, limit(Param.HEIGHT, height if height > 0 else usual.height)] + usual.wind + usual.color)
	change_value(i, Param.AMOUNT, limit(Param.AMOUNT, amount), frames, 0)
	last_number = effect_number(i)

# GES: changes a setting. amounts: as many as the setting has params
func change(number: int, setting: int, amounts: Array, frames: int, easing: int) -> void:
	if setting < 0 or setting >= SETTINGS.size():
		ScriptReport.error("GES: unknown setting %d" % setting)
		return
	var i := find_effect(number)
	if i == -1:
		return
	if is_leaving[i] == 1 and setting == ECLNames.WeatherSettings.WEATHER_AMOUNT:
		return   # it's on its way out
	for k in SETTINGS[setting].size():
		var p: int = SETTINGS[setting][k]
		change_value(i, p, limit(p, amounts[k]), frames, easing)

# GEX: less and less of it, then it's gone
func remove(number: int, frames: int) -> void:
	var i := find_effect(number)
	if i != -1:
		is_leaving[i] = 1
		change_value(i, Param.AMOUNT, 0, frames, 0)

# A value, inside its limits
func limit(p: int, amount: int) -> int:
	match p:
		Param.AMOUNT: return clampi(amount, 0, MAX_AMOUNT)
		Param.HEIGHT: return clampi(amount, GameBoard.UNIT, MAX_HEIGHT)
		Param.WIND_X, Param.WIND_Y: return clampi(amount, -MAX_WIND, MAX_WIND)
	return clampi(amount, 0, 255)

# --- One frame --------------------------------------------------------------------

@warning_ignore("integer_division")
# Simulates one frame
func step() -> void:
	step_values()
	var i := is_used.find(1)
	while i != -1:
		var at := i * stride
		drift_x[i] += value[at + Param.WIND_X]
		drift_y[i] += value[at + Param.WIND_Y]
		# In parts of the height, so nothing jumps when the height changes
		var fall: int = KINDS[kind[i]].fall
		fallen[i] = (fallen[i] + fall * FALL_TURN / value[at + Param.HEIGHT]) % (FALL_TURN * FALL_TURNS)
		age[i] += 1
		i = is_used.find(1, i + 1)

# End of a change
func finish(i: int, p: int) -> void:
	if p == Param.AMOUNT and is_leaving[i] == 1 and value[i * stride + p] == 0:
		is_used[i] = 0
		is_leaving[i] = 0
		stop_changes(i)
