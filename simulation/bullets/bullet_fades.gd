extends RefCounted
class_name BulletFades

# ---------------------------------------------------------------------------
# The despawn effect: bullets cancelled with an animation (the reverse of the
# spawn effect, BSP) leave the bullet pool at once (they can't hit, they free
# their slot) and live on here as pictures: each one stays where it was and
# grows to BulletRenderer.SPAWN_SCALE times its size while fading out.
#
#   bullets.fades.cancel(bullets, -1, DESPAWN_NORMAL)   every bullet
#
# Used at the end of a spell card, when the player dies, and by XCL GROUP
# FRAMES. Game state (part of GameState): a rollback replays the fades too.
# Drawn by BulletRenderer after the bullets, with the same sprites.
# ---------------------------------------------------------------------------

const MAX_FADES := 4096   # more than this at once: the rest just vanish
const DESPAWN_FAST := 8
const DESPAWN_NORMAL := 16
const DESPAWN_SLOW := 32

var is_used: PackedByteArray
var x_pos: PackedInt32Array
var y_pos: PackedInt32Array
var type: PackedInt32Array
var color: PackedInt32Array
var rot: PackedInt32Array      # sprite rotation: an index into BulletRenderer.ROT_COS / ROT_SIN
var scale: PackedInt32Array
var alpha: PackedInt32Array
var left: PackedInt32Array     # frames left
var total: PackedInt32Array    # frames of the whole fade
var cursor := 0                # where the search for a free slot starts

# Makes the fade pool
func _init() -> void:
	for array_name in ["is_used", "x_pos", "y_pos", "type", "color", "rot", "scale", "alpha", "left", "total"]:
		var array = get(array_name)
		array.resize(MAX_FADES)
		set(array_name, array)

# Removes the bullets of group g (-1: all) from the pool, each one fading out
# over `frames`. Returns how many bullets were removed.
@warning_ignore("integer_division")
# Removes a group of bullets, letting them fade out
func cancel(b: BulletManager, g: int, frames: int) -> int:
	if b.core_pools():
		return ClassDB.class_call_static(&"BulletCore", &"group_cancel", b, self, g, frames, Math.atan_table, BulletManager.CORE_CONSTANTS)
	var count := 0
	var i := -1
	while true:
		i = b.is_used.find(1, i + 1)
		if i == -1:
			break
		if g != -1 and b.group[i] != g:
			continue
		count += 1
		b.is_used[i] = 0
		add(b, i, frames)
	return count

@warning_ignore("integer_division")
# Adds the picture of a bullet, fading out over `frames`
func add(b: BulletManager, i: int, frames: int) -> void:
	if b.alpha[i] <= 0 or frames <= 0:
		return   # invisible: nothing to show
	var slot := free_slot()
	if slot == -1:
		return
	is_used[slot] = 1
	x_pos[slot] = b.x_pos[i]
	y_pos[slot] = b.y_pos[i]
	type[slot] = b.type[i]
	color[slot] = b.color[i]
	rot[slot] = sprite_rotation(b, i)
	scale[slot] = b.scale[i]
	alpha[slot] = b.alpha[i] * Ghosts.opacity(b.age[i], b.spawn_frames[i]) / 256
	left[slot] = frames
	total[slot] = frames

# Finds a free fade slot
func free_slot() -> int:
	var slot := is_used.find(0, cursor)
	if slot == -1:
		slot = is_used.find(0)
	if slot != -1:
		cursor = (slot + 1) % MAX_FADES
	return slot

# Rotation of a bullet's sprite (integers, it's game state)
func sprite_rotation(b: BulletManager, i: int) -> int:
	match b.rot_mode[i]:
		ECLNames.Rotation.AIMED:
			if b.gvx[i] == 0 and b.gvy[i] == 0:
				return b.angle[i] & GameBoard.ANGLE_MASK
			return Math.iatan2(b.dx[i] * BulletManager.GRAVITY_SHIFT + b.gvx[i], b.dy[i] * BulletManager.GRAVITY_SHIFT + b.gvy[i])
		ECLNames.Rotation.FIXED:
			return b.rot_value[i] & GameBoard.ANGLE_MASK
		ECLNames.Rotation.SPIN:
			return (b.rot_value[i] * b.age[i] - GameBoard.QUARTER_TURN) & GameBoard.ANGLE_MASK
		ECLNames.Rotation.SPIN_R:
			return (-b.rot_value[i] * b.age[i] - GameBoard.QUARTER_TURN) & GameBoard.ANGLE_MASK
	return 0

# Simulates one frame of the fades
func step() -> void:
	var i := -1
	while true:
		i = is_used.find(1, i + 1)
		if i == -1:
			break
		left[i] -= 1
		if left[i] <= 0:
			is_used[i] = 0

# Clears every fade
func clear() -> void:
	is_used.fill(0)
