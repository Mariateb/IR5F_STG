extends RefCounted
class_name BulletSpec

# ---------------------------------------------------------------------------
# A bullet's setup, with named fields: the readable version of a
# configuration row (BulletState.CFG_*). Like ZUN's "shooter" struct: fill in
# what the bullet should be, then fire it.
#
#   var spec := BulletSpec.new()
#   spec.type = ECLParser.BulletTypes.RICE
#   spec.color = ECLParser.BulletColors.RED
#   spec.accel = 8
#   spec.accel_frames = 30
#   spec.add_step(ECLParser.Steps.AIM, 0, 3 * GameBoard.UNIT)
#   bullets.spawn_spec(pos, angle, speed, spec)
#
# The enemy manager doesn't need this: its threads keep their setup in rows,
# filled field by field by the B instructions (which are already named).
# Use it in GDScript code that fires bullets itself, and to read a row:
#   print(BulletSpec.from_row(enemy_manager.bullet_cfg, thread * BulletManager.CFG_SIZE))
#
# Firing many bullets with the same spec: convert it once with to_row(),
# then pass the row to spawn() (spawn_spec() converts it on every call).
# Units: positions and speeds in units (1 pixel = GameBoard.UNIT), angles in
# 4096ths of a turn, sizes in 256ths, opacity 0-255.
# ---------------------------------------------------------------------------

# A bullet setup with named fields
var type: int = ECLParser.BulletTypes.SMALL_ORB
var color: int = ECLParser.BulletColors.WHITE
var rot_mode: int = ECLParser.Rotation.AIMED
var rot_value := 0
var radius := 0                       # hitbox radius, 0 = the type's default (BulletCatalog.HITBOX)
var group := 0
var scale := BulletState.NORMAL_SCALE
var scale_target := 0
var scale_frames := 0                 # 0 = no size tween
var alpha := BulletState.OPAQUE
var alpha_target := 0
var alpha_frames := 0                 # 0 = no opacity tween
var spawn_frames := 0                 # spawn effect length (BSP), 0 = none

# Behaviors
var offset := 0                       # starts this far from the firing point, along its angle
var delay := 0
var accel := 0
var accel_frames := 0                 # -1 = forever
var turn := 0
var turn_frames := 0                  # -1 = forever
var gravity := 0
var gravity_angle := 0
var wall_mode: int = BulletState.WallMode.NONE
var walls := 0                        # BulletState.WALL_* bits
var wall_count := 0
var random_angle := 0                 # used by the enemy manager when firing
var random_speed := 0
var event := 0                        # event label address + 1, 0 = none
var orbit_mode: int = BulletState.OrbitMode.NONE
var orbit_spin := 0
var react_kind := 0                   # ECLParser.Reactions + 1, 0 = none
var react_target := 0                 # ECLParser.Targets
var react_group := 0
var react_value := 0

# Step list: [kind, frames, a, b] per step, at most BulletState.MAX_STEPS
var steps: Array[PackedInt32Array] = []

# Adds a step
func add_step(kind: int, frames: int = 0, a: int = 0, b: int = 0) -> BulletSpec:
	if steps.size() >= BulletState.MAX_STEPS:
		push_error("BulletSpec: more than %d steps" % BulletState.MAX_STEPS)
		return self
	steps.append(PackedInt32Array([kind, frames, a, b]))
	return self

# The spec as a bullet setup row
func to_row() -> PackedInt32Array:
	var cfg := PackedInt32Array()
	cfg.resize(BulletState.CFG_SIZE)
	cfg[BulletState.CFG_TYPE] = type
	cfg[BulletState.CFG_COLOR] = color
	cfg[BulletState.CFG_ROT_MODE] = rot_mode
	cfg[BulletState.CFG_ROT_VALUE] = rot_value
	cfg[BulletState.CFG_RADIUS] = radius
	cfg[BulletState.CFG_GROUP] = group
	cfg[BulletState.CFG_SCALE] = scale
	cfg[BulletState.CFG_SCALE_TARGET] = scale_target
	cfg[BulletState.CFG_SCALE_FRAMES] = scale_frames
	cfg[BulletState.CFG_ALPHA] = alpha
	cfg[BulletState.CFG_ALPHA_TARGET] = alpha_target
	cfg[BulletState.CFG_ALPHA_FRAMES] = alpha_frames
	cfg[BulletState.CFG_OFFSET] = offset
	cfg[BulletState.CFG_DELAY] = delay
	cfg[BulletState.CFG_ACCEL] = accel
	cfg[BulletState.CFG_ACCEL_FRAMES] = accel_frames
	cfg[BulletState.CFG_TURN] = turn
	cfg[BulletState.CFG_TURN_FRAMES] = turn_frames
	cfg[BulletState.CFG_GRAVITY] = gravity
	cfg[BulletState.CFG_GRAVITY_ANGLE] = gravity_angle
	cfg[BulletState.CFG_WALL_MODE] = wall_mode
	cfg[BulletState.CFG_WALLS] = walls
	cfg[BulletState.CFG_WALL_COUNT] = wall_count
	cfg[BulletState.CFG_RANDOM_ANGLE] = random_angle
	cfg[BulletState.CFG_RANDOM_SPEED] = random_speed
	cfg[BulletState.CFG_EVENT] = event
	cfg[BulletState.CFG_ORBIT_MODE] = orbit_mode
	cfg[BulletState.CFG_ORBIT_SPIN] = orbit_spin
	cfg[BulletState.CFG_REACT_KIND] = react_kind
	cfg[BulletState.CFG_REACT_TARGET] = react_target
	cfg[BulletState.CFG_REACT_GROUP] = react_group
	cfg[BulletState.CFG_REACT_VALUE] = react_value
	cfg[BulletState.CFG_STEP_COUNT] = steps.size()
	for s in steps.size():
		for k in BulletState.STEP_SIZE:
			cfg[BulletState.CFG_STEPS + s * BulletState.STEP_SIZE + k] = steps[s][k]
	cfg[BulletState.CFG_SPAWN] = spawn_frames
	return cfg

# A spec from a bullet setup row
static func from_row(cfg: PackedInt32Array, row: int = 0) -> BulletSpec:
	var spec := BulletSpec.new()
	spec.type = cfg[row + BulletState.CFG_TYPE]
	spec.color = cfg[row + BulletState.CFG_COLOR]
	spec.rot_mode = cfg[row + BulletState.CFG_ROT_MODE]
	spec.rot_value = cfg[row + BulletState.CFG_ROT_VALUE]
	spec.radius = cfg[row + BulletState.CFG_RADIUS]
	spec.group = cfg[row + BulletState.CFG_GROUP]
	spec.scale = cfg[row + BulletState.CFG_SCALE]
	spec.scale_target = cfg[row + BulletState.CFG_SCALE_TARGET]
	spec.scale_frames = cfg[row + BulletState.CFG_SCALE_FRAMES]
	spec.alpha = cfg[row + BulletState.CFG_ALPHA]
	spec.alpha_target = cfg[row + BulletState.CFG_ALPHA_TARGET]
	spec.alpha_frames = cfg[row + BulletState.CFG_ALPHA_FRAMES]
	spec.offset = cfg[row + BulletState.CFG_OFFSET]
	spec.delay = cfg[row + BulletState.CFG_DELAY]
	spec.accel = cfg[row + BulletState.CFG_ACCEL]
	spec.accel_frames = cfg[row + BulletState.CFG_ACCEL_FRAMES]
	spec.turn = cfg[row + BulletState.CFG_TURN]
	spec.turn_frames = cfg[row + BulletState.CFG_TURN_FRAMES]
	spec.gravity = cfg[row + BulletState.CFG_GRAVITY]
	spec.gravity_angle = cfg[row + BulletState.CFG_GRAVITY_ANGLE]
	spec.wall_mode = cfg[row + BulletState.CFG_WALL_MODE]
	spec.walls = cfg[row + BulletState.CFG_WALLS]
	spec.wall_count = cfg[row + BulletState.CFG_WALL_COUNT]
	spec.random_angle = cfg[row + BulletState.CFG_RANDOM_ANGLE]
	spec.random_speed = cfg[row + BulletState.CFG_RANDOM_SPEED]
	spec.event = cfg[row + BulletState.CFG_EVENT]
	spec.orbit_mode = cfg[row + BulletState.CFG_ORBIT_MODE]
	spec.orbit_spin = cfg[row + BulletState.CFG_ORBIT_SPIN]
	spec.react_kind = cfg[row + BulletState.CFG_REACT_KIND]
	spec.react_target = cfg[row + BulletState.CFG_REACT_TARGET]
	spec.react_group = cfg[row + BulletState.CFG_REACT_GROUP]
	spec.react_value = cfg[row + BulletState.CFG_REACT_VALUE]
	spec.spawn_frames = cfg[row + BulletState.CFG_SPAWN]
	for s in mini(cfg[row + BulletState.CFG_STEP_COUNT], BulletState.MAX_STEPS):
		var base := row + BulletState.CFG_STEPS + s * BulletState.STEP_SIZE
		spec.steps.append(cfg.slice(base, base + BulletState.STEP_SIZE))
	return spec

# The spec as text (for print)
func _to_string() -> String:
	var parts := PackedStringArray()
	var default := BulletSpec.new()
	for p in get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.name == "steps":
			continue
		if get(p.name) != default.get(p.name):
			parts.append("%s=%s" % [p.name, get(p.name)])
	for s in steps:
		parts.append("step(%s)" % ", ".join(Array(s).map(func(v): return str(v))))
	return "BulletSpec(%s)" % ", ".join(parts)
