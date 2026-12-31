extends SceneryTweens
class_name SceneryObjects

# ---------------------------------------------------------------------------
# The objects and boxes of the 3D background (a part of GameState). A slot is:
#   0 to 63     one object (GOB) or box (GBX), gone once it's behind the camera
#   the others  many of them: a row (GOR, GBR), one every `spacing`, or a
#               scatter (GSR), one at random in every `spacing`. They go on
#               until they're stopped or removed
# Their settings change little by little (GDS); a row's change all of it.
# How they look: SceneryRenderer. Integers only, like SceneryState.
#
# Where a scatter puts its objects isn't kept: place_in_scatter works it out
# from its seed, always the same way. The sizes of a row of boxes (box_in_row) too.
# ---------------------------------------------------------------------------

const MAX_OBJECTS := 64      # single objects and boxes at once
const MAX_ROWS := 16         # rows and scatters at once
const SLOTS := MAX_OBJECTS + MAX_ROWS
const MAX_SCATTERED := 200   # objects of one scatter in sight
const FULL := 256
const NUMBERS := 128         # a number is generation * 128 + slot
const BEHIND := 300 * 256    # objects this far behind the camera are removed
const ENDLESS := 1 << 60     # last_z of a row that goes on
const MAX_SPEED := 64 * GameBoard.UNIT   # px a frame, either way

# What changes little by little
enum Param {
	X, Y,               # its middle, across the corridor. A scatter: the ground its objects stand on
	SIZE,               # 256 = the image's size (objects), or as it was made (boxes)
	ANGLE,              # tilt, clockwise
	FACING,             # turned around itself, to the right
	OPACITY,            # 0-256
	RED, GREEN, BLUE,   # tint, 0-255: multiplies the image
	GLOW,               # how much its bright parts shine, 256 = full
	SPEED,              # goes along the corridor on its own, per frame: + is away from the camera
	COUNT
}
const DEFAULTS := [0, 0, FULL, 0, 0, FULL, 255, 255, 255, 0, 0]

# What a setting of GDS changes (ECLNames.ObjectSettings order)
const SETTINGS := [
	[Param.X, Param.Y], [Param.SIZE], [Param.ANGLE], [Param.FACING], [Param.OPACITY],
	[Param.RED, Param.GREEN, Param.BLUE], [Param.GLOW], [Param.SPEED],
]

# --- State, per slot ------------------------------------------------------------
var is_used := PackedByteArray()
var generation := PackedInt32Array()
var is_leaving := PackedByteArray()      # gone once it has faded out
var prop := PackedInt32Array()           # its Prop, or a box's Surface
var box_w := PackedInt32Array()          # a box's size
var box_h := PackedInt32Array()          # 0: an object, not a box
var box_d := PackedInt32Array()          # 0: a flat rectangle
var size_seed := PackedInt32Array()      # rows of boxes of different sizes; 0: all the same
var min_box_w := PackedInt32Array()      # ...the smallest ones; box_w, box_h and box_d are the biggest
var min_box_h := PackedInt32Array()
var min_box_d := PackedInt32Array()
var image_size := PackedInt32Array()     # boxes: how wide one repeat of the image is; 0: it covers the height once
var z := PackedInt64Array()              # where it is along the corridor; the first one of a row
var last_z := PackedInt64Array()         # rows: none past this
var spacing := PackedInt32Array()        # rows and scatters
var scatter_seed := PackedInt32Array()   # 0: not a scatter
var area := PackedInt32Array()           # scatters: how wide...
var gap := PackedInt32Array()            # ...with nothing this wide in the middle
var min_size := PackedInt32Array()
var max_size := PackedInt32Array()
var last_number := 0                     # of the last one added, $DECORATION

# Makes the slots, all free
func _init() -> void:
	for a in [is_used, generation, is_leaving, prop, box_w, box_h, box_d, size_seed, min_box_w, min_box_h, min_box_d, image_size, z, last_z, spacing, scatter_seed, area, gap, min_size, max_size]:
		a.resize(SLOTS)
	make_values(SLOTS, Param.COUNT)

# Number of an object, for scripts
func object_number(i: int) -> int:
	return generation[i] * NUMBERS + i

# Slot of an object from its number: -1 if it's gone
func find_object(number: int) -> int:
	var i := number % NUMBERS
	if number < NUMBERS or i >= SLOTS or is_used[i] == 0 or object_number(i) != number:
		return -1
	return i

# --- Changes (the G instructions) -------------------------------------------------

# Puts an object or a box (box.y > 0) in a free slot. at_z: along the corridor
func add(what: int, x: int, y: int, size: int, at_z: int, box: Vector3i, glow: int) -> void:
	var slot := is_used.find(0)
	if slot == -1 or slot >= MAX_OBJECTS:
		ScriptReport.error("GOB / GBX: more than %d objects at once" % MAX_OBJECTS)
		return
	fill(slot, what, x, y, size, at_z, box, glow)

# Puts a row of them in a free slot
func add_row(what: int, x: int, y: int, every: int, size: int, at_z: int, box: Vector3i, glow: int) -> void:
	if every <= 0:
		ScriptReport.error("GOR / GBR: SPACING must be more than 0")
		return
	var slot := find_free_row()
	if slot != -1:
		fill(slot, what, x, y, size, at_z, box, glow)
		spacing[slot] = every

# Sets how wide the image is on the last box or row of boxes added
func set_image_size(wide: int) -> void:
	var i := find_object(last_number)
	if i != -1:
		image_size[i] = maxi(wide, 0)

# Gives the boxes of the last row added different sizes. smallest: 0 = no change that way
func vary_boxes(smallest: Vector3i, seed_value: int) -> void:
	var i := find_object(last_number)
	if i == -1:
		return
	size_seed[i] = (seed_value & 0x7FFFFFFF) | 1   # never 0
	min_box_w[i] = clampi(smallest.x, 1, box_w[i]) if smallest.x > 0 else box_w[i]
	min_box_h[i] = clampi(smallest.y, 1, box_h[i]) if smallest.y > 0 else box_h[i]
	min_box_d[i] = clampi(smallest.z, 0, box_d[i]) if smallest.z > 0 else box_d[i]

# GSR: scatters objects over the ground. sizes: the smallest and the biggest
func add_scatter(what: int, x: int, y: int, every: int, wide: int, middle_gap: int, sizes: Vector2i, at_z: int, glow: int, seed_value: int) -> void:
	var slot := find_free_row()
	if slot == -1:
		return
	fill(slot, what, x, y, FULL, at_z, Vector3i.ZERO, glow)
	spacing[slot] = maxi(every, 1)
	scatter_seed[slot] = (seed_value & 0x7FFFFFFF) | 1   # never 0
	area[slot] = maxi(wide, 0)
	gap[slot] = clampi(middle_gap, 0, area[slot])
	min_size[slot] = maxi(mini(sizes.x, sizes.y), 1)
	max_size[slot] = maxi(maxi(sizes.x, sizes.y), 1)

# A free slot for a row or a scatter, -1 if there's none
func find_free_row() -> int:
	var slot := is_used.find(0, MAX_OBJECTS)
	if slot == -1:
		ScriptReport.error("GOR / GBR / GSR: more than %d rows at once" % MAX_ROWS)
	return slot

# Fills a slot
func fill(i: int, what: int, x: int, y: int, size: int, at_z: int, box: Vector3i, glow: int) -> void:
	is_used[i] = 1
	generation[i] += 1
	is_leaving[i] = 0
	prop[i] = what
	box_w[i] = box.x
	box_h[i] = box.y
	box_d[i] = box.z
	z[i] = at_z
	last_z[i] = ENDLESS
	for a in [size_seed, min_box_w, min_box_h, min_box_d, image_size, spacing, scatter_seed, area, gap, min_size, max_size]:
		a[i] = 0
	reset_values(i, DEFAULTS)
	var given := { Param.X: x, Param.Y: y, Param.SIZE: size, Param.GLOW: glow }
	for p in given:
		value[i * stride + p] = limit(p, given[p])
	last_number = object_number(i)

# GDS: changes a setting. amounts: as many as the setting has params
func change(number: int, setting: int, amounts: Array, frames: int, easing: int) -> void:
	if setting < 0 or setting >= SETTINGS.size():
		ScriptReport.error("GDS: unknown setting %d" % setting)
		return
	var i := find_object(number)
	if i == -1:
		return
	for k in SETTINGS[setting].size():
		var p: int = SETTINGS[setting][k]
		change_value(i, p, limit(p, amounts[k]), frames, easing)

@warning_ignore("integer_division")
# GDE: nothing new comes in a row or a scatter past at_z. An object: nothing to stop
func stop(number: int, at_z: int) -> void:
	var i := find_object(number)
	if i >= MAX_OBJECTS:
		last_z[i] = mini(last_z[i], at_z + depth(i) / 2)

# GDX: fades out, then it's gone
func remove(number: int, frames: int) -> void:
	var i := find_object(number)
	if i != -1:
		is_leaving[i] = 1
		change_value(i, Param.OPACITY, 0, frames, 0)

# GOX: stops every row, or removes everything
func clear(now: bool, at_z: int) -> void:
	for i in SLOTS:
		if is_used[i] == 1:
			if now:
				free_slot(i)
			else:
				stop(object_number(i), at_z)

# A value, inside its limits
func limit(p: int, amount: int) -> int:
	match p:
		Param.SIZE: return maxi(amount, 1)
		Param.OPACITY: return clampi(amount, 0, FULL)
		Param.RED, Param.GREEN, Param.BLUE: return clampi(amount, 0, 255)
		Param.GLOW: return clampi(amount, 0, SceneryState.MAX_OBJECT_GLOW)
		Param.SPEED: return clampi(amount, -MAX_SPEED, MAX_SPEED)
	return amount

# --- Where they are ---------------------------------------------------------------

@warning_ignore("integer_division")
# How long it is along the corridor
func depth(i: int) -> int:
	return box_d[i] * value[i * stride + Param.SIZE] / FULL

# Size of a box; of the biggest one of a row
func box(i: int) -> Vector3i:
	return Vector3i(box_w[i], box_h[i], box_d[i])

# Size of the n-th box of a row
func box_in_row(i: int, n: int) -> Vector3i:
	var s := size_seed[i]
	if s == 0:
		return box(i)
	return Vector3i(
			min_box_w[i] + pick(s, n, 0) % (box_w[i] - min_box_w[i] + 1),
			min_box_h[i] + pick(s, n, 1) % (box_h[i] - min_box_h[i] + 1),
			min_box_d[i] + pick(s, n, 2) % (box_d[i] - min_box_d[i] + 1))

@warning_ignore("integer_division")
# The n-th object of a scatter: x and z from the scatter's own, and its size
func place_in_scatter(i: int, n: int) -> Vector3i:
	var s := scatter_seed[i]
	var from_middle := gap[i] / 2 + pick(s, n, 0) % ((area[i] - gap[i]) / 2 + 1)
	return Vector3i(
			from_middle if pick(s, n, 1) & 1 else -from_middle,
			n * spacing[i] + pick(s, n, 2) % spacing[i],
			min_size[i] + pick(s, n, 3) % (max_size[i] - min_size[i] + 1))

# A number that looks random, always the same for a seed, an object and a use
static func pick(seed_value: int, n: int, use: int) -> int:
	var h := (seed_value ^ (n * 0x9E3779B1) ^ (use * 0x85EBCA6B)) & 0xFFFFFFFF
	h = ((h ^ (h >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF
	h = ((h ^ (h >> 12)) * 0x297A2D39) & 0xFFFFFFFF
	return h ^ (h >> 15)

# --- One frame --------------------------------------------------------------------

@warning_ignore("integer_division")
# Simulates one frame. travel: the camera's; far: the end of the fog
func step(travel: int, far: int) -> void:
	step_values()
	var gone := travel - BEHIND
	var i := is_used.find(1)
	while i != -1:
		var speed := value[i * stride + Param.SPEED]
		z[i] += speed
		var end := z[i]
		if i >= MAX_OBJECTS:
			if last_z[i] < ENDLESS:
				last_z[i] += speed
			end = last_z[i]
		if end + depth(i) / 2 < gone or (i < MAX_OBJECTS and end > travel + 64 * far):
			free_slot(i)
		i = is_used.find(1, i + 1)

# Empties a slot
func free_slot(i: int) -> void:
	is_used[i] = 0
	is_leaving[i] = 0
	stop_changes(i)

# End of a change
func finish(i: int, p: int) -> void:
	if p == Param.OPACITY and is_leaving[i] == 1 and value[i * stride + p] == 0:
		free_slot(i)
