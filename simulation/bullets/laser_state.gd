extends RefCounted
class_name LaserState

# ---------------------------------------------------------------------------
# Lasers, in three kinds:
#   FIXED  (LFX) a beam from a point: a thin warning line first, then the
#                 beam, which widens from the line to its full width (GROW
#                 frames), stays on, then thins out and vanishes (FADE
#                 frames). Can follow its enemy and rotate.
#   SHOT   (LSH) a straight segment that flies like a long bullet.
#   CURVE  (LCV) a head that moves and turns like a bullet, with a body
#                 made of its last positions (a snake).
#   FOLDED         a SHOT that bounced: its body goes around the corners. Its
#                 points are its head, its corners and its tail.
# Like bullets, every laser has a group (X instructions), can be frozen, and
# takes from the thread's bullet setup: its color (BST), group (BGP), width
# scale (BSZ), opacity (BAL) and step list (BSQ). Steps steer the laser:
#   FIXED   TURN, ANGLE, AIM, CURVE, HOME rotate the beam
#   SHOT    SPEED, ACCEL change its speed; TURN, ANGLE, AIM, CURVE, HOME its
#           direction (it stays straight: turning rotates it whole)
#   CURVE   same as SHOT, applied to the head: the body follows
#   all     SIZE (width), FADE (opacity), HOLD
# Other steps are ignored by lasers.
# The ones that move also take the setup's acceleration (BAC), turn (BCV) and
# bounces (BWL BOUNCE, BWE); a CURVE its gravity (BGR) and wraps too (BWL WRAP).
#
# LaserManager is built in layers, like bullets:
#   LaserState        this file: what a laser is, and its geometry
#   LaserSimulation   what lasers do every frame
#   LaserManager      spawning, hit checks, group commands
# ---------------------------------------------------------------------------

# FIXED = beam, SHOT = moving segment, CURVE = snake, FOLDED = a SHOT that bounced
# (BulletCore: FOLDED is right after CURVE)
enum Kind { FIXED, SHOT, CURVE, FOLDED }

const MAX_LASERS := 64
const MAX_POINTS := 48          # body length limit of curvy lasers, in frames
const GROW_FRAMES := 8          # FIXED: default frames to widen from the warning line to full width
const FADE_FRAMES := 8          # FIXED: default frames to thin out and vanish
const FOLD_ANGLE := 64          # FOLDED: a new corner once it has turned this much (5.6 degrees)
const DEFAULT_WIDTH := 6 * GameBoard.UNIT

var is_used: PackedByteArray
var generation: PackedInt32Array # changes every time a slot is reused (laser_number)
var kind: PackedByteArray
var owner: PackedInt32Array      # enemy that fired it (runs its events), or -1
var owner_gen: PackedInt32Array
var attached: PackedByteArray    # FIXED: follows its owner
var event_address: PackedInt32Array   # BEV: address + 1, 0 = none
var x_pos: PackedInt32Array      # FIXED: origin, SHOT and CURVE: head
var y_pos: PackedInt32Array
var angle: PackedInt32Array
var speed: PackedInt32Array
var spin: PackedInt32Array       # FIXED: rotation per frame, CURVE: turn per frame
var length: PackedInt32Array     # FIXED/SHOT: units, CURVE: points
var width: PackedInt32Array
var warn: PackedInt32Array       # FIXED: warning frames
var active: PackedInt32Array     # FIXED: frames the beam is on (growing included)
var grow_frames: PackedInt32Array  # FIXED: frames to widen at the start of the beam (0 = at once)
var fade_frames: PackedInt32Array  # FIXED: frames to thin out at the end (after `active`)
var age: PackedInt32Array
var travelled: PackedInt32Array  # SHOT: distance the head has moved (the tail stretches up to LENGTH)
var color: PackedInt32Array
var group: PackedByteArray
var freeze: PackedInt32Array
var scale: PackedInt32Array       # width scale, 256 = as given
var scale_target: PackedInt32Array
var scale_frames: PackedInt32Array
var alpha: PackedInt32Array       # 0 = invisible (still hurts), 255 = opaque
var alpha_target: PackedInt32Array
var alpha_frames: PackedInt32Array
var ghost: PackedInt32Array       # 0, or if it's a ghost (Ghosts)

# Orders given to one laser (LTU, LTT, LAM, LMV), done over some frames.
# LaserSimulation.follow_orders does them, for C++ and GDScript alike
var is_ordered: PackedByteArray   # 1 while one of them is going on
var turn_left: PackedInt32Array   # how much it still has to turn
var turn_frames: PackedInt32Array
var move_x: PackedInt32Array      # FIXED: where its origin goes
var move_y: PackedInt32Array
var move_frames: PackedInt32Array

# From the bullet setup, as for bullets (not for FIXED)
var accel: PackedInt32Array
var accel_frames: PackedInt32Array  # -1 = forever
var curve: PackedInt32Array         # turn per frame (BCV), on top of a CURVE's spin
var curve_frames: PackedInt32Array
var gx: PackedInt32Array            # CURVE: gravity, and the fall so far (in GRAVITY_SHIFT ths)
var gy: PackedInt32Array
var gvx: PackedInt32Array
var gvy: PackedInt32Array
var wall_mode: PackedByteArray      # a BulletState.WallMode
var walls: PackedByteArray
var wall_count: PackedInt32Array
var bounce_event: PackedInt32Array  # BWE: address + 1, 0 = none
var fold_angle: PackedInt32Array    # FOLDED: its angle at its last corner

# Step list (copied from BSQ)
var step_count: PackedByteArray
var step_index: PackedByteArray
var step_timer: PackedInt32Array
var steps: PackedInt32Array

# Body points of CURVE and FOLDED lasers (ring buffer)
var points_x: PackedInt32Array
var points_y: PackedInt32Array
var point_count: PackedInt32Array
var point_head: PackedInt32Array

# Run the lasers in BulletCore (C++) when it's loaded; false = the GDScript version (same results). Not game state (NOT_STATE).
var use_core := BulletManager.HAS_CORE

var enemies_ref: WeakRef          # the EnemyManager, for owners' positions (weak: no reference cycle)
var player: PlayerState           # for AIM and HOME steps, set by EnemyManager
var events: PackedInt32Array      # queued events, BulletManager.EVENT_SIZE ints each

# Test for the C++ lasers (version 4)
func core_lasers() -> bool:
	return use_core and BulletManager.CORE_VERSION >= BulletManager.CORE_LASERS

# A laser as one number, for the scripts' variables: its slot and generation
# (like EnemyState.enemy_number). 0 = none
func laser_number(i: int) -> int:
	return 0 if i == -1 else generation[i] * MAX_LASERS + i

# The laser with that number, -1 if it's gone
@warning_ignore("integer_division")
func find_laser(number: int) -> int:
	if number <= 0:
		return -1
	var i := number % MAX_LASERS
	return i if is_used[i] == 1 and generation[i] == number / MAX_LASERS else -1

# ---------------------------------------------------------------------------
# Geometry (read only; BulletCore mirrors current_width and is_harmful)
# ---------------------------------------------------------------------------

# Adds the head to a curvy laser's body
func add_point(i: int) -> void:
	var head := (point_head[i] + 1) % MAX_POINTS
	point_head[i] = head
	points_x[i * MAX_POINTS + head] = x_pos[i]
	points_y[i * MAX_POINTS + head] = y_pos[i]
	point_count[i] = mini(point_count[i] + 1, length[i])

# Adds a corner to a FOLDED laser: its head goes on from here
func add_corner(i: int, x: int, y: int) -> void:
	var head := (point_head[i] + 1) % MAX_POINTS
	point_head[i] = head
	points_x[i * MAX_POINTS + head] = x
	points_y[i * MAX_POINTS + head] = y
	point_count[i] = mini(point_count[i] + 1, MAX_POINTS)

# Test for a laser whose body is its points
func has_points(i: int) -> bool:
	return kind[i] == Kind.CURVE or kind[i] == Kind.FOLDED

# Test for nothing between points k and k + 1: the laser went around the field there (wraps)
@warning_ignore("integer_division")
func is_gap(i: int, k: int) -> bool:
	if kind[i] != Kind.CURVE:
		return false
	var a := point(i, k)
	var b := point(i, k + 1)   # (not b - a: a Vector2i only holds 32 bits)
	return absi(b.x - a.x) > GameBoard.FIELD_WIDTH / 2 or absi(b.y - a.y) > GameBoard.FIELD_HEIGHT / 2

# Point k of a curvy laser's body (0 = head)
func point(i: int, k: int) -> Vector2i:
	var index := i * MAX_POINTS + (point_head[i] - k + MAX_POINTS) % MAX_POINTS
	return Vector2i(points_x[index], points_y[index])

# The far end of a FIXED or SHOT laser (SHOT: the tail, which trails the head)
@warning_ignore("integer_division")
# Far end of a straight laser
func end_point(i: int) -> Vector2i:
	var l := length[i]
	if kind[i] == Kind.SHOT:
		l = -mini(l, travelled[i])
	return Vector2i(x_pos[i] + Math.icos(angle[i]) * l / GameBoard.TRIG_SCALE, y_pos[i] + Math.isin(angle[i]) * l / GameBoard.TRIG_SCALE)

# Its front: the far end of a beam, the head of the others
func tip(i: int) -> Vector2i:
	return end_point(i) if kind[i] == Kind.FIXED else Vector2i(x_pos[i], y_pos[i])

# Test for a laser that can hurt
func is_harmful(i: int) -> bool:
	if not Ghosts.can_hit(age[i], ghost[i]):
		return false
	if kind[i] != Kind.FIXED:
		return true
	return age[i] >= warn[i] and age[i] < warn[i] + active[i]

# Width after BSZ / SIZE / XSIZ. A FIXED beam that is still widening (its
# first grow_frames frames) is only that wide so far: it hits as wide as it
# is drawn. (BulletCore's laser_width in bullet_core.cpp does the same.)
@warning_ignore("integer_division")
# Width of a laser right now
func current_width(i: int) -> int:
	var w := width[i] * scale[i] / BulletManager.NORMAL_SCALE
	if kind[i] == Kind.FIXED and grow_frames[i] > 0:
		var t := age[i] - warn[i] + 1   # frames of beam so far, this one included
		if t < grow_frames[i]:
			w = w * maxi(t, 0) / grow_frames[i]
	return w

# Angle from a laser to the player
func aim_angle(i: int) -> int:
	return Math.iatan2(player.x_pos - x_pos[i], player.y_pos - y_pos[i]) if player != null else angle[i]

# Test for a point outside the field
func outside(x: int, y: int) -> bool:
	var m := GameBoard.DESPAWN_MARGIN
	return x < -m or x > GameBoard.FIELD_WIDTH + m or y < -m or y > GameBoard.FIELD_HEIGHT + m
