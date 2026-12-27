extends RefCounted
class_name SceneryPlanes

# ---------------------------------------------------------------------------
# The flat surfaces of the 3D background (a part of GameState). Each one goes
# along the corridor, from behind the camera to past the fog: a floor, a
# ceiling, a wall, or anything between (its angle).
#   0 to 3     the corridor's sides (ECLNames.Sides order). They're always
#              there, where the corridor's size puts them (GSZ)
#   the others  added by a script (GPL), anywhere
# Their settings are the same, and most change little by little (GPS).
# How they look: SceneryRenderer. Integers only, like SceneryState.
#
# Scripts know a plane by its number (plane_number): the sides are 1 to 4, 5 is
# both walls and 6 every side; the others have one that's never used again.
# ---------------------------------------------------------------------------

const SIDES := 4
const MAX_PLANES := SIDES + 12
const FULL := 256
const DEFAULT_SIZE := 320 * GameBoard.UNIT   # of the image, on a plane with no width
const FIRST_NUMBER := 64                     # numbers past the sides': generation * 64 + slot
const MAX_SCROLL := 64 * GameBoard.UNIT      # px a frame, either way

# What changes little by little
enum Param {
	X, Y,               # its middle, across the corridor (0 0 = the corridor's middle, Y up)
	ANGLE,              # 0: flat, like a floor; 1024: upright, like a wall
	WIDTH,              # across; 0 = as far as one can see
	SIZE,               # width of one repeat of the image; 0 = stretched over the plane's width
	OPACITY,            # 0-256; 0 = not drawn
	RED, GREEN, BLUE,   # tint, 0-255: multiplies the image
	SCROLL_X, SCROLL_Y, # the image slides by this much a frame: across, and toward the camera
	GLOW,               # how much its bright parts shine, 256 = full
	MIX,                # crossfade: 0 = the old image, 256 = the new one
	COUNT
}
const DEFAULTS := [0, 0, 0, 0, 0, FULL, 255, 255, 255, 0, 0, 0, FULL]

# What a setting of GPS changes (ECLNames.PlaneSettings order)
const SETTINGS := [
	[Param.X, Param.Y], [Param.ANGLE], [Param.WIDTH], [Param.SIZE], [Param.OPACITY],
	[Param.RED, Param.GREEN, Param.BLUE], [Param.SCROLL_X, Param.SCROLL_Y], [Param.GLOW],
]
const NOT_FOR_SIDES := [Param.X, Param.Y, Param.ANGLE, Param.WIDTH]

# --- State, per plane -----------------------------------------------------------
var is_used := PackedByteArray()
var generation := PackedInt32Array()
var is_upright := PackedByteArray()     # the image stands up (top = up), as on a wall
var is_leaving := PackedByteArray()     # gone once it has faded out
var surface_from := PackedInt32Array()  # ECLNames.Surfaces: the old image of a crossfade...
var surface_to := PackedInt32Array()    # ...and the one it has, or will have
var size_from := PackedInt32Array()     # SIZE of the old image
var slide_x := PackedInt64Array()       # how far the image has slid
var slide_y := PackedInt64Array()
# Param.COUNT values per plane
var value := PackedInt32Array()
var tween_from := PackedInt32Array()
var tween_to := PackedInt32Array()
var tween_elapsed := PackedInt32Array()
var tween_total := PackedInt32Array()
var tween_ease := PackedInt32Array()
var is_changing := PackedByteArray()
var last_number := 0                    # of the last one added, $PLANE

# Makes the planes: only the corridor's sides
func _init(sides: Array) -> void:
	for a in [is_used, generation, is_upright, is_leaving, surface_from, surface_to, size_from, slide_x, slide_y]:
		a.resize(MAX_PLANES)
	for a in [value, tween_from, tween_to, tween_elapsed, tween_total, tween_ease, is_changing]:
		a.resize(MAX_PLANES * Param.COUNT)
	for k in SIDES:
		reset(k, sides[k])
		is_upright[k] = int(k >= ECLNames.Sides.LEFT_WALL)

# Gives a plane the default settings
func reset(i: int, surface: int) -> void:
	is_used[i] = 1
	is_leaving[i] = 0
	surface_from[i] = surface
	surface_to[i] = surface
	size_from[i] = 0
	slide_x[i] = 0
	slide_y[i] = 0
	for p in Param.COUNT:
		value[i * Param.COUNT + p] = DEFAULTS[p]
		is_changing[i * Param.COUNT + p] = 0

# --- Numbers --------------------------------------------------------------------

# Number of a plane, for scripts
func plane_number(i: int) -> int:
	return i + 1 if i < SIDES else generation[i] * FIRST_NUMBER + i

# Slots of the planes a number stands for: none if it's gone
func find_planes(number: int) -> Array:
	if number >= 1 and number <= SIDES:
		return [number - 1]
	if number == ECLNames.Sides.WALLS + 1:
		return [ECLNames.Sides.LEFT_WALL, ECLNames.Sides.RIGHT_WALL]
	if number == ECLNames.Sides.ALL_SIDES + 1:
		return range(SIDES)
	var i := number % FIRST_NUMBER
	if number < FIRST_NUMBER or i < SIDES or i >= MAX_PLANES or is_used[i] == 0 or plane_number(i) != number:
		return []
	return [i]

# --- Changes (the G instructions) -------------------------------------------------

# GPL: adds a plane. Past the last slot, it's ignored
func add(surface: int, x: int, y: int, angle: int, width: int, size: int, opacity: int, glow: int, upright: bool) -> void:
	last_number = 0
	if not is_surface("GPL", surface):
		return
	var i := is_used.find(0)
	if i == -1:
		ScriptReport.error("GPL: more than %d planes at once" % (MAX_PLANES - SIDES), "%d planes at most, besides the corridor's sides: this one is ignored" % (MAX_PLANES - SIDES))
		return
	reset(i, surface)
	generation[i] += 1
	is_upright[i] = int(upright)
	var given := { Param.X: x, Param.Y: y, Param.ANGLE: angle, Param.WIDTH: width, Param.SIZE: size, Param.OPACITY: opacity, Param.GLOW: glow }
	for p in given:
		value[i * Param.COUNT + p] = limit(p, given[p])
	last_number = plane_number(i)

# GPS: changes a setting of a plane. amounts: as many as the setting has params
func change(number: int, setting: int, amounts: Array, frames: int, easing: int) -> void:
	if setting < 0 or setting >= SETTINGS.size():
		ScriptReport.error("GPS: unknown setting %d" % setting)
		return
	for i in find_planes(number):
		for k in SETTINGS[setting].size():
			var p: int = SETTINGS[setting][k]
			if i < SIDES and p in NOT_FOR_SIDES:
				ScriptReport.error("GPS: a side of the corridor stays where GSZ puts it", "a side of the corridor can't be moved, turned or resized: Background.set_size does it, or hide it and add a plane")
				return
			set_param(i, p, limit(p, amounts[k]), frames, easing)

# GPT, GTX: another image, crossfading. size: its Param.SIZE
func set_surface(op: String, number: int, surface: int, size: int, frames: int) -> void:
	if not is_surface(op, surface):
		return
	for i in find_planes(number):
		var at: int = i * Param.COUNT
		# Fading already: start the new fade from what shows most now
		if value[at + Param.MIX] * 2 >= FULL:
			surface_from[i] = surface_to[i]
			size_from[i] = value[at + Param.SIZE]
		surface_to[i] = surface
		set_param(i, Param.SIZE, limit(Param.SIZE, size), 0, 0)
		value[at + Param.MIX] = 0
		set_param(i, Param.MIX, FULL, frames, 0)

# GPX: fades out, then it's gone
func remove(number: int, frames: int) -> void:
	for i in find_planes(number):
		if i < SIDES:
			ScriptReport.error("GPX: a side of the corridor can't be removed", "a side of the corridor can't be removed: hide it with Background.hide_side")
			return
		is_leaving[i] = 1
		set_param(i, Param.OPACITY, 0, frames, 0)

# Test for a surface that exists
func is_surface(op: String, surface: int) -> bool:
	if surface < 0 or surface >= AssetList.surfaces.size():
		ScriptReport.error("%s: unknown surface %d" % [op, surface])
		return false
	return true

# A value, inside its limits
func limit(p: int, amount: int) -> int:
	match p:
		Param.WIDTH, Param.SIZE: return maxi(amount, 0)
		Param.OPACITY: return clampi(amount, 0, FULL)
		Param.RED, Param.GREEN, Param.BLUE: return clampi(amount, 0, 255)
		Param.SCROLL_X, Param.SCROLL_Y: return clampi(amount, -MAX_SCROLL, MAX_SCROLL)
		Param.GLOW: return clampi(amount, 0, SceneryState.MAX_OBJECT_GLOW)
	return amount

# Changes a value over some frames. A width or a size of 0 is a word, not a
# length ("as far as one can see", "stretched"): from it or to it, at once
func set_param(i: int, p: int, target: int, frames: int, easing: int) -> void:
	var at := i * Param.COUNT + p
	if frames <= 0 or (p in [Param.WIDTH, Param.SIZE] and (target == 0 or value[at] == 0)):
		is_changing[at] = 0
		value[at] = target
		finish(i, p)
		return
	tween_from[at] = value[at]
	tween_to[at] = target
	tween_elapsed[at] = 0
	tween_total[at] = frames
	tween_ease[at] = easing
	is_changing[at] = 1

# --- One frame --------------------------------------------------------------------

@warning_ignore("integer_division")
# Simulates one frame of the planes
func step() -> void:
	var at := is_changing.find(1)
	while at != -1:
		tween_elapsed[at] += 1
		if tween_elapsed[at] >= tween_total[at]:
			value[at] = tween_to[at]
			is_changing[at] = 0
			finish(at / Param.COUNT, at % Param.COUNT)
		else:
			var progress := Math.easing(tween_elapsed[at], tween_total[at], tween_ease[at])
			value[at] = tween_from[at] + (tween_to[at] - tween_from[at]) * progress / GameBoard.TRIG_SCALE
		at = is_changing.find(1, at + 1)
	var i := is_used.find(1)
	while i != -1:
		slide_x[i] += value[i * Param.COUNT + Param.SCROLL_X]
		slide_y[i] += value[i * Param.COUNT + Param.SCROLL_Y]
		i = is_used.find(1, i + 1)

# End of a change
func finish(i: int, p: int) -> void:
	if p == Param.OPACITY and is_leaving[i] == 1 and value[i * Param.COUNT + p] == 0:
		is_used[i] = 0
		is_leaving[i] = 0
		for k in Param.COUNT:
			is_changing[i * Param.COUNT + k] = 0
