extends RefCounted
class_name BulletState

# ---------------------------------------------------------------------------
# What a bullet is.
#
# The bullets live in a fixed pool of GameBoard.MAX_BULLETS slots, created
# once at startup (like ZUN's games: no allocation while bullets fly).
# A bullet is not an object: it is slot i of every array below, so
# "bullet i's speed" is speed[i]. Reading the list below top to bottom is
# reading the bullet "struct":
#
#   SLOT
#     is_used          1 = this slot holds a live bullet
#     generation       +1 every time the slot is reused (tells old and new apart)
#     age              frames since it was fired
#
#   POSITION AND HITBOX
#     x_pos, y_pos     position, in units (1 pixel = GameBoard.UNIT)
#     radius           hitbox radius, in units, before scaling
#
#   LOOK
#     type, color      sprite (ECLNames.BulletTypes / BulletColors)
#     rot_mode         how the sprite turns (ECLNames.Rotation)
#     rot_value        angle for FIXED, angle per frame for SPIN
#     scale            size, 256 = normal (scales the sprite AND the hitbox)
#     alpha            opacity 0-255 (0 = invisible but still hits)
#     scale_target, scale_frames, alpha_target, alpha_frames
#                      tweens: change toward the target over that many frames
#     spawn_frames     length of the spawn effect (BSP), 0 = none. While
#                      age < spawn_frames the bullet is drawn bigger and
#                      see-through, shrinking in (BulletRenderer), and can't
#                      hit (is_harmless). It moves as usual (BDL holds it still).
#                      From Ghosts.GHOST on, it says if it's a ghost
#
#   MOVEMENT
#     angle            direction, 0-4095 (4096 = full turn)
#     speed            units per frame
#     dx, dy           velocity, computed from angle and speed (calc_velocity)
#     gx, gy           gravity, added to gvx/gvy every frame
#     gvx, gvy         velocity from gravity, stored times 256
#
#   BEHAVIORS (set when fired, from the configuration row)
#     delay            frames to wait in place before moving (BDL)
#     accel, accel_frames   speed change per frame, for that many frames (-1 = forever)
#     turn, turn_frames     angle change per frame, for that many frames (-1 = forever)
#     wall_mode, walls, wall_count
#                      bounce or wrap (WallMode) on these walls (WALL_* bits),
#                      this many times
#     freeze           frames frozen by XFZ (nothing happens, not even aging)
#
#   ORBIT (BOR): moves in polar coordinates around a center
#     orbit_mode       OrbitMode: around a fixed point, its enemy, or a bullet
#     orbit_cx, orbit_cy   the center
#     orbit_r          the radius (grows by speed every frame)
#     orbit_spin       polar angle change per frame (angle = the polar angle)
#     parent_bullet, parent_bullet_gen   the bullet orbited in FOLLOW_BULLET mode
#
#   STEP LIST (BSQ): steps that run one after another
#     step_count       number of steps
#     step_index       the current step
#     step_timer       frames spent in the current step
#     steps            MAX_STEPS x STEP_SIZE ints per bullet: kind, frames, a, b
#
#   REACTIONS (BRC): what happens when it touches a laser or bullet
#     react_kind       ECLNames.Reactions + 1 (0 = none)
#     react_target     ECLNames.Targets (lasers or bullets)
#     react_group      group it reacts to, -1 = any
#     react_value      the reaction's parameter (BURST: event parameter)
#
#   OWNER, GROUP AND EVENTS
#     owner, owner_gen the enemy that fired it (-1 = none), for events and orbits
#     group            group 0-15, for X instructions and reactions
#     event_address    label run by its events (BEV), address + 1 (0 = none)
#     bounce_event     label run when it bounces (BWE), address + 1 (0 = none)
#     near             bursts when it comes this close to the player (BNP), 0 = off
#     emit_timer       (set to 0 when fired, not used yet)
#     values           VALUE_COUNT numbers it carries for its events (BVL).
#                      Written only for the bullets fired with some
#
#   TRAIL (BTR): written only for the bullets fired with one
#     has_trail        1 = look at the lines below
#     trail_gen        the generation it was written for: another one means the
#                      slot was reused by a bullet without a trail
#     trail_address    label that sets up the bullet left every trail_every frames
#     trail_angle, trail_speed   how that one leaves
#     trail_varies     1 = its setup has random values: run for each bullet
#
#   HP (BHP): written only for the bullets fired with some
#     has_hp           1 = the player's shots hit it: look at the lines below
#     hp_gen           like trail_gen
#     hp               what's left
#     death_event      label run when it's shot down (BDE), address + 1 (0 = none)
#
#   TOUCHING OTHER BULLETS (BTC): written only for the bullets fired with it
#     has_touch        1 = look at the lines below
#     touch_gen        like trail_gen
#     touch_groups     the groups it reacts to, one bit each
#     touch_event      label run when it touches one, address + 1
#     touching, touching_gen   the bullet it touches now (-1 = none): the event
#                      runs once per contact, not every frame
#
# The bullet's setup when fired comes from a configuration row: CFG_SIZE ints
# (CFG_* below). The enemy manager keeps one row per thread, filled by the
# B instructions; BulletSpec is the same thing with named fields.
#
# BulletCore (C++) finds these arrays by name: renaming one means renaming it
# in bullet_core.cpp too. Reordering or regrouping is fine. A new per-bullet
# array is allocated by itself (allocate), is game state by itself
# (GameState), but BulletCore won't know it: add it to TAKE_ALL in
# bullet_core.cpp if the C++ loops must move or copy it.
# ---------------------------------------------------------------------------

# Bullet setup row layout

const CFG_TYPE := 0
const CFG_COLOR := 1
const CFG_ROT_MODE := 2
const CFG_ROT_VALUE := 3
const CFG_RADIUS := 4
const CFG_GROUP := 5
# Size and opacity: like the look, kept by BRS
const CFG_SCALE := 6          # size, 256 = normal (BSZ)
const CFG_SCALE_TARGET := 7
const CFG_SCALE_FRAMES := 8
const CFG_ALPHA := 9          # opacity, 0-255 (BAL)
const CFG_ALPHA_TARGET := 10
const CFG_ALPHA_FRAMES := 11
# Behaviors start here (reset by BRS)
const CFG_OFFSET := 12
const CFG_DELAY := 13
const CFG_ACCEL := 14
const CFG_ACCEL_FRAMES := 15
const CFG_TURN := 16
const CFG_TURN_FRAMES := 17
const CFG_GRAVITY := 18
const CFG_GRAVITY_ANGLE := 19
const CFG_WALL_MODE := 20
const CFG_WALLS := 21
const CFG_WALL_COUNT := 22
const CFG_RANDOM_ANGLE := 23
const CFG_RANDOM_SPEED := 24
const CFG_EVENT := 25          # event label address + 1 (0 = no event)
const CFG_ORBIT_MODE := 26     # OrbitMode
const CFG_ORBIT_SPIN := 27
const CFG_REACT_KIND := 28     # reaction + 1 (0 = none), see ECLNames.Reactions (BRC)
const CFG_REACT_TARGET := 29   # ECLNames.Targets
const CFG_REACT_GROUP := 30
const CFG_REACT_VALUE := 31
const CFG_STEP_COUNT := 32
const CFG_STEPS := 33          # MAX_STEPS steps of STEP_SIZE ints: kind, frames, a, b
const MAX_STEPS := 20
const STEP_SIZE := 4
const STEP_LISTS := 256   # different lists kept, to begin with
# After the steps so CORE_CONSTANTS keeps its size
const CFG_SPAWN := CFG_STEPS + MAX_STEPS * STEP_SIZE
# These two are reset by BRS
const CFG_BOUNCE_EVENT := CFG_SPAWN + 1   # event label address + 1 (0 = none)
const CFG_NEAR := CFG_SPAWN + 2           # distance to the player (0 = off)
const CFG_VALUES := CFG_NEAR + 1          # 1 if the bullet carries values (BVL), then VALUE_COUNT of them
const VALUE_COUNT := 4
const CFG_TRAIL := CFG_VALUES + 1 + VALUE_COUNT   # trail label address + 1 (0 = none, BTR)
const CFG_TRAIL_EVERY := CFG_TRAIL + 1
const CFG_TRAIL_ANGLE := CFG_TRAIL + 2
const CFG_TRAIL_SPEED := CFG_TRAIL + 3
const CFG_TRAIL_VARIES := CFG_TRAIL + 4
const CFG_HP := CFG_TRAIL + 5               # 0 = shots go through it (BHP)
const CFG_DEATH_EVENT := CFG_HP + 1         # label address + 1 (0 = none, BDE)
const CFG_TOUCH_GROUPS := CFG_HP + 2        # the groups it reacts to, one bit each (0 = none, BTC)
const CFG_TOUCH_EVENT := CFG_HP + 3         # label address + 1
const CFG_SIZE := CFG_HP + 4

const MAX_GROUPS := 16

# Bullet event layout

const EVENT_SIZE := 12  # owner, owner generation, address, x, y, angle, speed, param, color, bullet, bullet generation, length
const EV_OWNER := 0
const EV_GEN := 1
const EV_ADDRESS := 2
const EV_X := 3
const EV_Y := 4
const EV_ANGLE := 5
const EV_SPEED := 6
const EV_PARAM := 7
const EV_COLOR := 8
const EV_BULLET := 9
const EV_BULLET_GEN := 10
const EV_LENGTH := 11     # lasers: their length (units), bullets: 0, TRAIL_EVENT for a trail
const TRAIL_EVENT := -1   # its param: 1 if its setup varies
const TOUCH_EVENT := -2   # minus the slot of the other bullet; its param: that one's generation

# --- Units and modes --------------------------------------------------------

const NORMAL_SCALE := 256
const OPAQUE := 255
const DEFAULT_RADIUS := 2 * GameBoard.UNIT
const GRAVITY_SHIFT := 256   # gravity velocity is stored with 8 extra bits of precision

enum WallMode { NONE, BOUNCE, WRAP, BOUNCE_EDGE }   # it bounces with its middle, or with the edge of its picture
# A path: PATH_STEPS + 1 points x y, evenly spaced, from the first one (0 0)
const PATH_STEPS := 64
const PATH_SIZE := (PATH_STEPS + 1) * 2
const MAX_PATHS := 64
enum OrbitMode { NONE, FIXED, FOLLOW, FOLLOW_BULLET }
const WALL_LEFT := 1
const WALL_RIGHT := 2
const WALL_TOP := 4
const WALL_BOTTOM := 8

static var DEFAULT_CFG := make_default_cfg()

# Default bullet setup
static func make_default_cfg() -> PackedInt32Array:
	var cfg := PackedInt32Array()
	cfg.resize(CFG_SIZE)
	cfg[CFG_TYPE] = ECLNames.BulletTypes.SMALL_ORB
	cfg[CFG_COLOR] = ECLNames.BulletColors.WHITE
	cfg[CFG_ROT_MODE] = ECLNames.Rotation.AIMED
	cfg[CFG_SCALE] = NORMAL_SCALE
	cfg[CFG_ALPHA] = OPAQUE
	return cfg

# --- The bullet "struct" (see the list at the top) -------------------------

# Bullet pool: bullet i is slot i of every array
var is_used: PackedByteArray
var generation: PackedInt32Array
var age: PackedInt32Array

# Position and hitbox
var x_pos: PackedInt32Array
var y_pos: PackedInt32Array
var radius: PackedInt32Array

# Look
var type: PackedInt32Array
var color: PackedInt32Array
var rot_mode: PackedByteArray
var rot_value: PackedInt32Array
var scale: PackedInt32Array
var scale_target: PackedInt32Array
var scale_frames: PackedInt32Array
var alpha: PackedInt32Array
var alpha_target: PackedInt32Array
var alpha_frames: PackedInt32Array
var spawn_frames: PackedInt32Array

# Movement
var angle: PackedInt32Array
var speed: PackedInt32Array
var dx: PackedInt32Array
var dy: PackedInt32Array
var gx: PackedInt32Array
var gy: PackedInt32Array
var gvx: PackedInt32Array
var gvy: PackedInt32Array

# Behaviors
var delay: PackedInt32Array
var accel: PackedInt32Array
var accel_frames: PackedInt32Array
var turn: PackedInt32Array
var turn_frames: PackedInt32Array
var wall_mode: PackedByteArray
var walls: PackedByteArray
var wall_count: PackedInt32Array
var freeze: PackedInt32Array

# Orbit
var orbit_mode: PackedByteArray
var orbit_cx: PackedInt32Array
var orbit_cy: PackedInt32Array
var orbit_r: PackedInt32Array
var orbit_spin: PackedInt32Array
var parent_bullet: PackedInt32Array
var parent_bullet_gen: PackedInt32Array

# Step list
var step_count: PackedByteArray
var step_index: PackedByteArray
var step_timer: PackedInt32Array
var step_list: PackedInt32Array      # which one of step_lists (nothing if step_count is 0)
var paths: PackedInt32Array          # what FOLLOW steps follow: PATH_SIZE ints each, shared by the bullets

# Reactions
var react_kind: PackedByteArray
var react_target: PackedByteArray
var react_group: PackedInt32Array
var react_value: PackedInt32Array

# Owner, group and events
var owner: PackedInt32Array
var owner_gen: PackedInt32Array
var group: PackedByteArray
var event_address: PackedInt32Array
var emit_timer: PackedInt32Array
var bounce_event: PackedInt32Array
var near: PackedInt32Array
var values: PackedInt32Array         # VALUE_COUNT per bullet
var has_trail: PackedByteArray
var trail_gen: PackedInt32Array
var trail_address: PackedInt32Array
var trail_every: PackedInt32Array
var trail_angle: PackedInt32Array
var trail_speed: PackedInt32Array
var trail_varies: PackedByteArray
var has_hp: PackedByteArray
var hp_gen: PackedInt32Array
var hp: PackedInt32Array
var death_event: PackedInt32Array
var has_touch: PackedByteArray
var touch_gen: PackedInt32Array
var touch_groups: PackedInt32Array
var touch_event: PackedInt32Array
var touching: PackedInt32Array
var touching_gen: PackedInt32Array

# --- Shared state (not per bullet) ------------------------------------------

# The step lists of the bullets, MAX_STEPS * STEP_SIZE ints each: the bullets of
# a setup share one (BulletManager.find_step_list)
var step_lists: PackedInt32Array
var step_list_numbers := {}         # the steps of each one -> its number
var step_list_limit := STEP_LISTS   # that many: the ones no bullet has anymore are dropped

var player: PlayerState
var enemies_ref: WeakRef            # the EnemyManager, for owners' positions (weak: no reference cycle)
var enemies: EnemyManager           # valid during step() only
var lasers: LaserManager            # set by EnemyManager, for reactions to lasers
var events: PackedInt32Array        # queued events, EVENT_SIZE ints each
var event_values: PackedInt32Array  # the values of their bullets, VALUE_COUNT each (the bullet may be gone when they run)
var bullet_reactions := false       # some bullet reacts to bullets: group lists are built every frame
var triggers_used := false          # some bullet was fired with BWE or BNP: a BulletCore too old for them isn't used
var group_members: Array[PackedInt32Array] = []   # live bullets of each group (reactions)
var deferred: PackedInt32Array      # bullets orbiting bullets, moved last
var spawn_effects_used := false     # some bullet was fired with BSP (not state: tells the renderer, see BulletRenderer.draw)

# Packed arrays that are not one value per bullet (allocate() skips them)
const NOT_PER_BULLET := ["paths", "step_lists", "values", "events", "event_values", "deferred"]

var slots_used := 0   # the slots from here on never had a bullet (count_used)

# How many slots of the pool have had a bullet: a bullet takes the first free
# one, so the others are all at the end, and full of 0 (GameState.save_object)
func count_used() -> int:
	while slots_used < GameBoard.MAX_BULLETS and generation[slots_used] != 0:
		slots_used += 1
	return slots_used

# Makes the bullet pool: every per-bullet array (any PackedByteArray or
# PackedInt32Array variable not in NOT_PER_BULLET) gets MAX_BULLETS slots.
# A new per-bullet array only needs its `var` line above.
func allocate() -> void:
	var n := GameBoard.MAX_BULLETS
	for p in get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.name in NOT_PER_BULLET:
			continue
		if p.type == TYPE_PACKED_BYTE_ARRAY or p.type == TYPE_PACKED_INT32_ARRAY:
			var array = get(p.name)
			array.resize(n)
			set(p.name, array)
	values.resize(n * VALUE_COUNT)
	group_members.clear()
	for g in MAX_GROUPS:
		group_members.append(PackedInt32Array())
