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
	SIDE_MIX_0, SIDE_MIX_1, SIDE_MIX_2, SIDE_MIX_3,   # crossfade of each side's surface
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
}
const PARAMS := 44
const MAX_WOBBLE := 12 * 256   # px: less than the background's margin, so its edges never show
const MAX_GLOW := 4 * 256             # glow intensity, 4x full
const MAX_OBJECT_GLOW := 2 * 256      # an object's own glow, 2x full
const MAX_GLOW_RADIUS := 1024 * GameBoard.UNIT   # px(1024)
const MAX_FX_SPEED := 8 * 256  # wobble / haze speed limit, either way
const MAX_BLUR := 24 * 256  # px: blur and glow radius limit
const FULL := 256          # a mix all the way
const NONE := -1           # no image / no spell background
const SIDES := 4           # floor, ceiling, left wall, right wall (ECLNames.Sides order)

const MAX_OBJECTS := 64    # single objects and boxes (GOB, GBX) at once
const MAX_ROWS := 8        # rows of them (GOR, GBR) at once
const BEHIND := 300 * 256  # objects this far behind the camera are removed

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

var side_from := PackedInt32Array()      # each side's surface; while a side crossfades,
var side_to := PackedInt32Array()        # it shows side_from fading into side_to
var image_from := NONE                   # still images (GIM)
var image_to := NONE
var spell := NONE                        # spell card background (GSC)

# Single objects (GOB) and boxes (GBX): what it is, position across, absolute
# position along the corridor (z), size. A box has a height: its prop is then a
# Surface, and w h d its size in units (d 0: a flat rectangle)
var obj_prop := PackedInt32Array()
var obj_x := PackedInt32Array()
var obj_y := PackedInt32Array()
var obj_z := PackedInt32Array()
var obj_size := PackedInt32Array()       # 0 = free slot
var obj_w := PackedInt32Array()
var obj_h := PackedInt32Array()          # 0 = an object, not a box
var obj_d := PackedInt32Array()
var obj_glow := PackedInt32Array()       # how much its bright parts shine, 256 = full
# Rows (GOR, GBR): one object every row_spacing, from row_start to row_end along the corridor
var row_prop := PackedInt32Array()
var row_x := PackedInt32Array()
var row_y := PackedInt32Array()
var row_spacing := PackedInt32Array()
var row_size := PackedInt32Array()       # 0 = free slot
var row_w := PackedInt32Array()          # boxes, as above
var row_h := PackedInt32Array()
var row_d := PackedInt32Array()
var row_glow := PackedInt32Array()
var row_start := PackedInt64Array()
var row_end := PackedInt64Array()

# Makes the background state
func _init() -> void:
	value = defaults()
	for a in [tween_from, tween_to, tween_elapsed, tween_total, tween_ease]:
		a.resize(PARAMS)
	side_from = PackedInt32Array(DEFAULT_SURFACES)
	side_to = PackedInt32Array(DEFAULT_SURFACES)
	for a in [obj_prop, obj_x, obj_y, obj_z, obj_size, obj_w, obj_h, obj_d, obj_glow]:
		a.resize(MAX_OBJECTS)
	for a in [row_prop, row_x, row_y, row_spacing, row_size, row_w, row_h, row_d, row_glow, row_start, row_end]:
		a.resize(MAX_ROWS)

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

# GTX: changes a side's surface
func set_surface(side: int, surface: int, frames: int) -> void:
	if surface < 0 or surface >= AssetList.surfaces.size():
		ScriptReport.error("GTX: unknown surface %d" % surface)
		return
	var which: Array = [side]
	if side == ECLNames.Sides.WALLS:
		which = [ECLNames.Sides.LEFT_WALL, ECLNames.Sides.RIGHT_WALL]
	elif side == ECLNames.Sides.ALL_SIDES:
		which = range(SIDES)
	elif side < 0 or side >= SIDES:
		ScriptReport.error("GTX: unknown side %d" % side)
		return
	for k in which:
		# Fading already: start the new fade from what shows most now
		if value[Param.SIDE_MIX_0 + k] * 2 >= FULL:
			side_from[k] = side_to[k]
		side_to[k] = surface
		value[Param.SIDE_MIX_0 + k] = 0
		set_param(Param.SIDE_MIX_0 + k, FULL, frames)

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

# GOB: adds an object
func add_object(prop: int, x: int, y: int, size: int, distance: int, glow: int = 0) -> void:
	if prop < 0 or prop >= AssetList.props.size():
		ScriptReport.error("GOB: unknown object %d" % prop)
		return
	place(prop, x, y, maxi(size, 1), distance, Vector3i.ZERO, glow)

# GBX: adds a box (width, height, depth)
func add_box(surface: int, x: int, y: int, box: Vector3i, distance: int, glow: int = 0) -> void:
	if check_box("GBX", surface, box):
		place(surface, x, y, FULL, distance, Vector3i(box.x, box.y, maxi(box.z, 0)), glow)

# Test for a box that can be made
func check_box(op: String, surface: int, box: Vector3i) -> bool:
	if surface < 0 or surface >= AssetList.surfaces.size():
		ScriptReport.error("%s: unknown surface %d" % [op, surface])
		return false
	if box.x <= 0 or box.y <= 0:
		ScriptReport.error("%s: WIDTH and HEIGHT must be more than 0" % op)
		return false
	return true

@warning_ignore("integer_division")
# Puts an object or a box in a free slot. At the end of the fog (distance 0), a
# box's front starts there, not its middle, so it doesn't pop in
func place(prop: int, x: int, y: int, size: int, distance: int, box: Vector3i, glow: int) -> void:
	var slot := obj_size.find(0)
	if slot == -1:
		ScriptReport.error("GOB / GBX: more than %d objects at once" % MAX_OBJECTS)
		return
	obj_prop[slot] = prop
	obj_x[slot] = x
	obj_y[slot] = y
	obj_z[slot] = travel + (distance if distance > 0 else value[Param.FOG_FAR] + box.z / 2)
	obj_size[slot] = size
	obj_w[slot] = box.x
	obj_h[slot] = box.y
	obj_d[slot] = box.z
	obj_glow[slot] = clampi(glow, 0, MAX_OBJECT_GLOW)

# GOR: adds a row of objects
func add_row(prop: int, x: int, y: int, spacing: int, size: int, glow: int = 0) -> void:
	if prop < 0 or prop >= AssetList.props.size():
		ScriptReport.error("GOR: unknown object %d" % prop)
		return
	place_row(prop, x, y, spacing, maxi(size, 1), Vector3i.ZERO, glow)

# GBR: adds a row of boxes
func add_box_row(surface: int, x: int, y: int, spacing: int, box: Vector3i, glow: int = 0) -> void:
	if check_box("GBR", surface, box):
		place_row(surface, x, y, spacing, FULL, Vector3i(box.x, box.y, maxi(box.z, 0)), glow)

@warning_ignore("integer_division")
# Puts a row of objects or boxes in a free slot
func place_row(prop: int, x: int, y: int, spacing: int, size: int, box: Vector3i, glow: int) -> void:
	if spacing <= 0:
		ScriptReport.error("GOR / GBR: SPACING must be more than 0")
		return
	var slot := row_size.find(0)
	if slot == -1:
		ScriptReport.error("GOR / GBR: more than %d rows at once" % MAX_ROWS)
		return
	row_prop[slot] = prop
	row_x[slot] = x
	row_y[slot] = y
	row_spacing[slot] = spacing
	row_size[slot] = size
	row_w[slot] = box.x
	row_h[slot] = box.y
	row_d[slot] = box.z
	row_glow[slot] = clampi(glow, 0, MAX_OBJECT_GLOW)
	row_start[slot] = travel + value[Param.FOG_FAR] + box.z / 2
	row_end[slot] = 1 << 60

@warning_ignore("integer_division")
# GOX: stops the rows
func clear_objects(now: bool) -> void:
	for r in MAX_ROWS:
		if row_size[r] > 0:
			if now:
				row_size[r] = 0
			else:
				row_end[r] = mini(row_end[r], travel + value[Param.FOG_FAR] + row_d[r] / 2)
	if now:
		obj_size.fill(0)

# --- One frame -------------------------------------------------------------------

@warning_ignore("integer_division")
# Simulates one frame of the background
func step() -> void:
	for p in PARAMS:
		if tween_total[p] > 0:
			tween_elapsed[p] += 1
			var progress := Math.easing(tween_elapsed[p], tween_total[p], tween_ease[p])
			value[p] = tween_from[p] + (tween_to[p] - tween_from[p]) * progress / GameBoard.TRIG_SCALE
			if tween_elapsed[p] >= tween_total[p]:
				value[p] = tween_to[p]
				tween_total[p] = 0
				finish(p)
	travel += value[Param.SPEED]
	ticks += 1
	wobble_phase = (wobble_phase + value[Param.FX_WOBBLE_SPEED]) & GameBoard.ANGLE_MASK
	haze_drift += value[Param.FX_HAZE_SPEED]
	# Objects and rows left behind
	var gone := travel - BEHIND
	for i in MAX_OBJECTS:
		if obj_size[i] > 0 and (obj_z[i] + obj_d[i] / 2 < gone or obj_z[i] > travel + 64 * value[Param.FOG_FAR]):
			obj_size[i] = 0
	for r in MAX_ROWS:
		if row_size[r] > 0 and row_end[r] + row_d[r] / 2 < gone:
			row_size[r] = 0

# End of a change
func finish(p: int) -> void:
	if p >= Param.SIDE_MIX_0 and p <= Param.SIDE_MIX_3 and value[p] >= FULL:
		var k := p - Param.SIDE_MIX_0
		side_from[k] = side_to[k]
		value[p] = 0
	elif p == Param.IMAGE_SWAP and value[p] >= FULL:
		image_from = image_to
		value[p] = 0
	elif p == Param.IMAGE_MIX and value[p] <= 0:
		image_from = NONE
		image_to = NONE
	elif p == Param.SPELL_MIX and value[p] <= 0:
		spell = NONE
