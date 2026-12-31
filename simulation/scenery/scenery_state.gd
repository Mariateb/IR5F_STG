extends RefCounted
class_name SceneryState

# ---------------------------------------------------------------------------
# The stage background, as game state: where the camera is in the corridor,
# how it looks, the objects in it. The G instructions (stage commands) change
# it, step() moves it on by one frame, and SceneryRenderer draws it. It is
# part of GameState (saved and restored with the rest), so replays and
# rollbacks show exactly the same background.
#
# Everything here is an integer, like the rest of the game state:
#   positions and sizes in units (256 = 1 px), angles 0-4095, mixes 0-256.
#
# Values that change smoothly (speed, camera, fog...) are PARAMS: each one has
# its current value and, while it changes, a tween (from, to, frames, easing).
# set_param() starts a change; step() advances them all.
# ---------------------------------------------------------------------------

# Background values that change smoothly
enum Param {
	SPEED,                 # travel per frame
	PITCH, YAW, ROLL,      # camera angles
	CAM_X, CAM_Y,          # camera position across the corridor (0 0 = its middle)
	FOV,                   # vertical field of view
	WIDTH, HEIGHT,         # corridor size
	FOG_NEAR, FOG_FAR,     # fog distances
	FOG_R, FOG_G, FOG_B,   # fog color, 0-255
	LIGHT,                 # brightness, 256 = normal
	IMAGE_MIX,             # 0 = corridor, 256 = still image
	IMAGE_SWAP,            # crossfade from image_from to image_to
	SPELL_MIX,             # spell card background's opacity
	FX_BLUR,               # effects (GFX), in ECLNames.Effects order: blur radius in units
	FX_GLOW,               # glow intensity, 256 = full, up to 4x
	FX_GLOW_LEVEL,         # brightness that starts glowing, 0-256
	FX_GLOW_SIZE,          # glow radius in units
	FX_SATURATION,         # 256 = normal, 0 = grey
	FX_CONTRAST,           # 256 = normal
	FX_VIGNETTE,           # shadow around the border, 0-256
	FX_VIGNETTE_SIZE,      # how far in it reaches, 0-256
	FX_WOBBLE,             # wave size in units
	FX_WOBBLE_SPEED,       # angle units a frame
	FX_HAZE,               # drifting fog, 0-256
	FX_HAZE_SPEED,         # drift in units a frame
	FX_VIGNETTE_R, FX_VIGNETTE_G, FX_VIGNETTE_B,   # border shadow color, 0-255 (GVC)
	FX_HAZE_R, FX_HAZE_G, FX_HAZE_B,               # haze color, 0-255 (GHC)
	FX_GLOW_X, FX_GLOW_Y, FX_GLOW_RADIUS,          # glow area in field units, radius 0 = everywhere (GGA)
	SKY_MIX,               # the sky's image: 0 = none, 256 = there
	SKY_SWAP,              # crossfade from sky_from to sky_to
	SKY_R, SKY_G, SKY_B,   # the sky's color, 0-255
	SKY_COLOR_MIX,         # 0 = the fog's color instead, 256 = the sky's own
	SKY_FOG,               # how high the fog goes in the sky, an angle
	SKY_SPEED,             # angle units the sky turns in a second
	BEND_X, BEND_Y,        # how far right and up the corridor has gone BEND_AT ahead (GBE)
	FOG_OPACITY,           # how much the fog hides at its end: 256 = everything (GFO)
	FOG_SCREEN,            # fog over the whole background, as much everywhere: 0-256 (GFS)
}
const PARAMS := 52
const BEND_AT := 1000                    # px: a bend grows with the square of the distance ahead
const MAX_BEND := 1000 * GameBoard.UNIT  # px(1000), either way
const MAX_WOBBLE := 12 * 256   # px: less than the background's margin, so its edges never show
const MAX_GLOW := 4 * 256             # glow intensity, 4x full
const MAX_OBJECT_GLOW := 2 * 256      # an object's own glow, 2x full
const MAX_GLOW_RADIUS := 1024 * GameBoard.UNIT   # px(1024)
const MAX_FX_SPEED := 8 * 256  # wobble / haze speed limit, either way
const MAX_BLUR := 24 * 256  # px: blur and glow radius limit
const FULL := 256          # a mix all the way
const NONE := -1           # no image / no spell background

const MAX_SKY_SPEED := GameBoard.ANGLE_UNIT   # a full turn a second, either way
@warning_ignore("integer_division")
const DEFAULT_SKY_WIDTH := GameBoard.ANGLE_UNIT / 6   # 60 degrees

const DEFAULT_SURFACES := [   # floor, ceiling, left wall, right wall
	ECLNames.Surfaces.STONE_FLOOR, ECLNames.Surfaces.BEAM_CEILING,
	ECLNames.Surfaces.BRICK_WALL, ECLNames.Surfaces.BRICK_WALL,
]

# Default background values
static func defaults() -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(PARAMS)
	d[Param.SPEED] = 384                                   # 1.5 px a frame
	d[Param.PITCH] = -40 * GameBoard.ANGLE_UNIT / 360      # looking down at the floor ahead, walls on both sides
	d[Param.CAM_Y] = 120 * GameBoard.UNIT                  # 80 px under the ceiling
	d[Param.FOV] = 60 * GameBoard.ANGLE_UNIT / 360
	d[Param.WIDTH] = 320 * GameBoard.UNIT
	d[Param.HEIGHT] = 400 * GameBoard.UNIT
	d[Param.FOG_NEAR] = 350 * GameBoard.UNIT
	d[Param.FOG_FAR] = 1500 * GameBoard.UNIT
	d[Param.FOG_R] = 40
	d[Param.FOG_G] = 16
	d[Param.FOG_B] = 48
	d[Param.FOG_OPACITY] = FULL
	d[Param.LIGHT] = FULL
	d[Param.FX_GLOW_LEVEL] = 160
	d[Param.FX_GLOW_SIZE] = 10 * GameBoard.UNIT
	d[Param.FX_SATURATION] = FULL
	d[Param.FX_CONTRAST] = FULL
	d[Param.FX_VIGNETTE_SIZE] = 128
	d[Param.FX_WOBBLE_SPEED] = 32
	d[Param.FX_HAZE_SPEED] = 64
	d[Param.FX_HAZE_R] = 200
	d[Param.FX_HAZE_G] = 205
	d[Param.FX_HAZE_B] = 225
	d[Param.FX_GLOW_X] = GameBoard.FIELD_WIDTH >> 1
	d[Param.FX_GLOW_Y] = GameBoard.FIELD_HEIGHT >> 1
	d[Param.SKY_FOG] = 20 * GameBoard.ANGLE_UNIT / 360
	return d

# --- State --------------------------------------------------------------------
var value := PackedInt32Array()          # every PARAM's current value
var tween_from := PackedInt32Array()
var tween_to := PackedInt32Array()
var tween_elapsed := PackedInt32Array()
var tween_total := PackedInt32Array()    # 0: not changing
var tween_ease := PackedInt32Array()

var travel := 0                          # how far the camera has gone, in units
var ticks := 0                           # frames so far (animations)
var wobble_phase := 0                    # angle units, + WOBBLE_SPEED a frame
var haze_drift := 0                      # units, + HAZE_SPEED a frame

var planes := SceneryPlanes.new(DEFAULT_SURFACES)   # the corridor's sides and the script's planes: its own part of GameState
var objects := SceneryObjects.new()      # the objects, boxes, rows and scatters: its own part too
var weather := SceneryWeather.new()      # mist, rain, snow...: its own part too
var image_from := NONE                   # still images (GIM)
var image_to := NONE
var spell := NONE                        # spell card background (GSC)
var sky_from := NONE                     # images of the sky (GSK), how wide they are and where
var sky_to := NONE                       # their bottom is above the horizon (angles)
var sky_width_from := DEFAULT_SKY_WIDTH
var sky_width_to := DEFAULT_SKY_WIDTH
var sky_bottom_from := 0
var sky_bottom_to := 0
var sky_drift := 0                       # how far the sky has turned: 60 = one angle unit
var bend_turned := 0                     # how far the camera has turned right with the bends: SPEED * BEND_X, added up

# Makes the background state
func _init() -> void:
	value = defaults()
	for a in [tween_from, tween_to, tween_elapsed, tween_total, tween_ease]:
		a.resize(PARAMS)

# --- Changes (the G instructions) -----------------------------------------------

# Changes a value over some frames
func set_param(p: int, target: int, frames: int = 0, easing: int = 0) -> void:
	if frames <= 0:
		value[p] = target
		tween_total[p] = 0
		finish(p)
		return
	tween_from[p] = value[p]
	tween_to[p] = target
	tween_elapsed[p] = 0
	tween_total[p] = frames
	tween_ease[p] = easing

# GFX: changes a background effect
func set_effect(effect: int, amount: int, frames: int, easing: int) -> void:
	if effect < 0 or effect >= ECLNames.Effects.size():
		return
	if effect == ECLNames.Effects.BLUR or effect == ECLNames.Effects.GLOW_SIZE:
		amount = clampi(amount, 0, MAX_BLUR)
	elif effect in [ECLNames.Effects.GLOW_LEVEL, ECLNames.Effects.VIGNETTE, ECLNames.Effects.VIGNETTE_SIZE, ECLNames.Effects.HAZE]:
		amount = clampi(amount, 0, FULL)
	elif effect == ECLNames.Effects.GLOW:
		amount = clampi(amount, 0, MAX_GLOW)
	elif effect == ECLNames.Effects.WOBBLE:
		amount = clampi(amount, 0, MAX_WOBBLE)
	elif effect == ECLNames.Effects.WOBBLE_SPEED or effect == ECLNames.Effects.HAZE_SPEED:
		amount = clampi(amount, -MAX_FX_SPEED, MAX_FX_SPEED)
	else:
		amount = maxi(amount, 0)
	set_param(Param.FX_BLUR + effect, amount, frames, easing)

# GVC / GHC: a color (three params from `first`) over some frames
func set_color(first: int, r: int, g: int, b: int, frames: int) -> void:
	set_param(first, clampi(r, 0, 255), frames)
	set_param(first + 1, clampi(g, 0, 255), frames)
	set_param(first + 2, clampi(b, 0, 255), frames)

# GGA: where the glow is: a circle around X Y (field units), fading out
# from half the radius to the radius. RADIUS 0: the whole background
func set_glow_area(x: int, y: int, radius: int, frames: int, easing: int) -> void:
	set_param(Param.FX_GLOW_X, x, frames, easing)
	set_param(Param.FX_GLOW_Y, y, frames, easing)
	set_param(Param.FX_GLOW_RADIUS, clampi(radius, 0, MAX_GLOW_RADIUS), frames, easing)

# GIM: shows a still image
func set_image(image: int, frames: int) -> void:
	if image < 0 or image >= AssetList.images.size():
		set_param(Param.IMAGE_MIX, 0, frames)
		return
	if value[Param.IMAGE_MIX] == 0 or image_to == NONE:
		image_from = image   # from the corridor: the image fades in
		image_to = image
		set_param(Param.IMAGE_MIX, FULL, frames)
	else:
		image_from = image_to   # from another image: crossfade
		image_to = image
		value[Param.IMAGE_SWAP] = 0
		set_param(Param.IMAGE_SWAP, FULL, frames)
		set_param(Param.IMAGE_MIX, FULL, frames)

# GSC: shows a spell background
func set_spell(id: int, frames: int) -> void:
	if id < 0 or id >= AssetList.backdrops.size():
		set_param(Param.SPELL_MIX, 0, frames)
		return
	spell = id
	set_param(Param.SPELL_MIX, FULL, frames)

# GSK: an image in the sky. width: how wide it is, bottom: how high above the
# horizon it starts (angles). It's repeated sideways
func set_sky(image: int, frames: int, width: int, bottom: int) -> void:
	if image < 0 or image >= AssetList.images.size():
		set_param(Param.SKY_MIX, 0, frames)
		return
	width = clampi(width if width > 0 else DEFAULT_SKY_WIDTH, 1, GameBoard.ANGLE_UNIT)
	var is_first := value[Param.SKY_MIX] == 0 or sky_to == NONE
	if not is_first and tween_total[Param.SKY_SWAP] > 0 and value[Param.SKY_SWAP] * 2 >= FULL:
		sky_from = sky_to   # changing already: start from what shows most now
		sky_width_from = sky_width_to
		sky_bottom_from = sky_bottom_to
	sky_to = image
	sky_width_to = width
	sky_bottom_to = bottom
	value[Param.SKY_SWAP] = 0
	set_param(Param.SKY_SWAP, FULL, 0 if is_first else frames)
	set_param(Param.SKY_MIX, FULL, frames)

# GBE: bends the corridor
func set_bend(x: int, y: int, frames: int, easing: int) -> void:
	set_param(Param.BEND_X, clampi(x, -MAX_BEND, MAX_BEND), frames, easing)
	set_param(Param.BEND_Y, clampi(y, -MAX_BEND, MAX_BEND), frames, easing)

# GKC: the sky's own color, instead of the fog's
func set_sky_color(r: int, g: int, b: int, frames: int) -> void:
	set_color(Param.SKY_R, r, g, b, 0 if value[Param.SKY_COLOR_MIX] == 0 else frames)
	set_param(Param.SKY_COLOR_MIX, FULL, frames)

# GKX: back to the fog's color everywhere
func hide_sky(frames: int) -> void:
	set_param(Param.SKY_MIX, 0, frames)
	set_param(Param.SKY_COLOR_MIX, 0, frames)

# Test for a sky that isn't only the fog's color
func has_sky() -> bool:
	return value[Param.SKY_MIX] > 0 or value[Param.SKY_COLOR_MIX] > 0

@warning_ignore("integer_division")
# Where something new goes along the corridor. At the end of the fog (distance
# 0), a box's front starts there, not its middle, so it doesn't pop in
func new_z(distance: int, depth: int) -> int:
	return travel + (distance if distance > 0 else value[Param.FOG_FAR] + depth / 2)

# GOB: adds an object
func add_object(prop: int, x: int, y: int, size: int, distance: int, glow: int = 0) -> void:
	objects.last_number = 0
	if check_prop("GOB", prop):
		objects.add(prop, x, y, maxi(size, 1), new_z(distance, 0), Vector3i.ZERO, glow)

# GBX: adds a box (width, height, depth)
func add_box(surface: int, x: int, y: int, box: Vector3i, distance: int, glow: int = 0) -> void:
	objects.last_number = 0
	if check_box("GBX", surface, box):
		box.z = maxi(box.z, 0)
		objects.add(surface, x, y, FULL, new_z(distance, box.z), box, glow)

# GOR: adds a row of objects
func add_row(prop: int, x: int, y: int, spacing: int, size: int, glow: int = 0, distance: int = 0) -> void:
	objects.last_number = 0
	if check_prop("GOR", prop):
		objects.add_row(prop, x, y, spacing, maxi(size, 1), new_z(distance, 0), Vector3i.ZERO, glow)

# GBR: adds a row of boxes
func add_box_row(surface: int, x: int, y: int, spacing: int, box: Vector3i, glow: int = 0, distance: int = 0) -> void:
	objects.last_number = 0
	if check_box("GBR", surface, box):
		box.z = maxi(box.z, 0)
		objects.add_row(surface, x, y, spacing, FULL, new_z(distance, box.z), box, glow)

@warning_ignore("integer_division")
# GSR: scatters objects at random, about `amount` between the camera and the end of the fog
func add_scatter(prop: int, x: int, y: int, amount: int, width: int, gap: int, sizes: Vector2i, distance: int, glow: int, seed_value: int) -> void:
	objects.last_number = 0
	if check_prop("GSR", prop):
		amount = clampi(amount, 1, SceneryObjects.MAX_SCATTERED)
		objects.add_scatter(prop, x, y, value[Param.FOG_FAR] / amount, width, gap, sizes, new_z(distance, 0), glow, seed_value)

# GDE: stops one row or scatter
func stop_objects(number: int) -> void:
	objects.stop(number, travel + value[Param.FOG_FAR])

# GOX: stops the rows
func clear_objects(now: bool) -> void:
	objects.clear(now, travel + value[Param.FOG_FAR])

# Test for an object that exists
func check_prop(op: String, prop: int) -> bool:
	if prop < 0 or prop >= AssetList.props.size():
		ScriptReport.error("%s: unknown object %d" % [op, prop])
		return false
	return true

# Test for a box that can be made
func check_box(op: String, surface: int, box: Vector3i) -> bool:
	if surface < 0 or surface >= AssetList.surfaces.size():
		ScriptReport.error("%s: unknown surface %d" % [op, surface])
		return false
	if box.x <= 0 or box.y <= 0:
		ScriptReport.error("%s: WIDTH and HEIGHT must be more than 0" % op)
		return false
	return true

# --- One frame -------------------------------------------------------------------

# Simulates one frame of the background
func step() -> void:
	for p in PARAMS:
		if tween_total[p] > 0:
			tween_elapsed[p] += 1
			var progress := Math.easing(tween_elapsed[p], tween_total[p], tween_ease[p])
			@warning_ignore("integer_division")
			value[p] = tween_from[p] + (tween_to[p] - tween_from[p]) * progress / GameBoard.TRIG_SCALE
			if tween_elapsed[p] >= tween_total[p]:
				value[p] = tween_to[p]
				tween_total[p] = 0
				finish(p)
	planes.step()
	travel += value[Param.SPEED]
	objects.step(travel, value[Param.FOG_FAR])
	weather.step()
	sky_drift += value[Param.SKY_SPEED]
	bend_turned += value[Param.SPEED] * value[Param.BEND_X]
	ticks += 1
	wobble_phase = (wobble_phase + value[Param.FX_WOBBLE_SPEED]) & GameBoard.ANGLE_MASK
	haze_drift += value[Param.FX_HAZE_SPEED]

# End of a change
func finish(p: int) -> void:
	if p == Param.IMAGE_SWAP and value[p] >= FULL:
		image_from = image_to
		value[p] = 0
	elif p == Param.IMAGE_MIX and value[p] <= 0:
		image_from = NONE
		image_to = NONE
	elif p == Param.SKY_SWAP and value[p] >= FULL:
		sky_from = sky_to
		sky_width_from = sky_width_to
		sky_bottom_from = sky_bottom_to
		value[p] = 0
	elif p == Param.SKY_MIX and value[p] <= 0:
		sky_from = NONE
		sky_to = NONE
	elif p == Param.SPELL_MIX and value[p] <= 0:
		spell = NONE
