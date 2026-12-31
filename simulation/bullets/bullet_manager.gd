extends BulletSimulation
class_name BulletManager

# ---------------------------------------------------------------------------
# The bullet pool, as the rest of the game sees it:
#   spawn()            fire one bullet (from a configuration row or a BulletSpec)
#   step()             advance every bullet one frame (C++ when available)
#   group_*()          X instructions: act on bullets already fired
#   hits(), in_group(), bullet_info()   questions about bullets
#
# What a bullet is: bullet_state.gd. What it does every frame:
# bullet_simulation.gd. This class inherits both, so `bullets.x_pos`,
# `BulletManager.CFG_TYPE` etc. all work as before.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# BulletCore (C++ GDExtension): runs step() compiled, bit for bit the same.
# Without the extension, the GDScript version (BulletSimulation.simulate) runs.
# ---------------------------------------------------------------------------

# Is BulletCore (C++) loaded, and recent enough? An older build doesn't know
# every laser: everything runs in GDScript then, slower but the same
static var HAS_CORE: bool = find_core()
var use_core := HAS_CORE   # set to false to run the GDScript version (e.g. to compare)
# Which BulletCore is loaded: 1 = before BulletCore.version() existed,
# 2 = knows the spawn effect (BSP). With version 1, volleys with a spawn
# effect are fired in GDScript, and BulletRenderer draws in GDScript once
# one was fired. Rebuild the .dll to get it all in C++ again.
static var CORE_VERSION: int = core_version() if HAS_CORE else 0
const CORE_SPAWN_EFFECT := 2   # the first version with the spawn effect
# Version 3: the group commands (group_clear / freeze / step / cancel), the
# cancel fades' drawing and the player check (graze, bullet and laser hits)
const CORE_POOLS := 3
# Version 4: the lasers (LaserManager.step and group_step; group_clear /
# group_freeze serve both pools)
const CORE_LASERS := 4
# Version 5: the lasers' triangles for drawing (LaserRenderer.build)
const CORE_LASER_MESH := 5
# Version 6: bounce events and bursting near the player (BWE, BNP)
const CORE_TRIGGERS := 6
# Version 7: paths (FOLLOW steps) and areas
const CORE_PATHS := 7
# Version 8: lasers that accelerate, turn, fall, bounce and wrap
const CORE_LASER_MOVES := 8
# Version 9: the 64x64 bullets' drawing
# Version 10: bullets that bounce with their edge
# Version 11: LOOK gives the hitbox of the new type, bullets of any size hit,
# step lists shared by the bullets (step_lists)
# Version 12: the bullets that touch each other, count_bullets, several volleys
# at once (WaitingVolleys), and the setup rows of the scripts (copy_setup, write_setup)
const CORE_TOUCHES := 12
# Version 13: the sheet of each bullet type (BulletCatalog.CELL): the project's own types
# Version 14: ghosts (Ghosts)
# Version 15: the player's shots (PlayerShots.step)
const CORE_SHOTS := 15
const CORE_OLDEST := 14   # the oldest one the game uses

# The version of the BulletCore that's there, 0 = none
static func core_version() -> int:
	if not ClassDB.class_exists("BulletCore"):
		return 0
	return ClassDB.class_call_static(&"BulletCore", &"version") if ClassDB.class_has_method(&"BulletCore", &"version") else 1

# Test for a BulletCore the game can use
static func find_core() -> bool:
	var found := core_version()
	if found > 0 and found < CORE_OLDEST:
		push_warning("BulletCore is version %d, the game needs %d: rebuild it (bullet_core/). Until then, bullets run in GDScript" % [found, CORE_OLDEST])
	return found >= CORE_OLDEST

# Constants passed to C++ (same order as bullet_core.cpp)
static var CORE_CONSTANTS := make_constants()

# Lists them. Again when the project's own bullet types are read (BulletCatalog.build)
static func make_constants() -> PackedInt32Array:
	return PackedInt32Array([
		GameBoard.MAX_BULLETS, GameBoard.ANGLE_UNIT, GameBoard.ANGLE_MASK, GameBoard.QUARTER_TURN,
		GameBoard.TRIG_SCALE, GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT, GameBoard.DESPAWN_MARGIN,
		NORMAL_SCALE, OPAQUE, GRAVITY_SHIFT, MAX_STEPS, STEP_SIZE, MAX_GROUPS,
		WALL_LEFT, WALL_RIGHT, WALL_TOP, WALL_BOTTOM,
		WallMode.BOUNCE, WallMode.WRAP,
		OrbitMode.NONE, OrbitMode.FOLLOW, OrbitMode.FOLLOW_BULLET,
		ECLNames.Steps.ACCEL, ECLNames.Steps.CURVE, ECLNames.Steps.SPEED, ECLNames.Steps.TURN,
		ECLNames.Steps.ANGLE, ECLNames.Steps.AIM, ECLNames.Steps.LOOK, ECLNames.Steps.EMIT,
		ECLNames.Steps.POP, ECLNames.Steps.HOME, ECLNames.Steps.SIZE, ECLNames.Steps.FADE,
		ECLNames.Targets.LASERS, ECLNames.Reactions.BURST,
		LaserManager.MAX_LASERS, LaserManager.MAX_POINTS,
		LaserManager.Kind.FIXED, LaserManager.Kind.SHOT, LaserManager.Kind.CURVE,
		ECLNames.Rotation.FIXED, ECLNames.Rotation.AIMED, ECLNames.Rotation.SPIN, ECLNames.Rotation.SPIN_R,
		Math.ATAN_SIZE, ECLNames.BulletColors.size(), GameBoard.UNIT,
		# spawn_many: the configuration row layout, and a few values
		CFG_TYPE, CFG_COLOR, CFG_ROT_MODE, CFG_ROT_VALUE, CFG_RADIUS, CFG_GROUP,
		CFG_SCALE, CFG_SCALE_TARGET, CFG_SCALE_FRAMES, CFG_ALPHA, CFG_ALPHA_TARGET, CFG_ALPHA_FRAMES,
		CFG_OFFSET, CFG_DELAY, CFG_ACCEL, CFG_ACCEL_FRAMES, CFG_TURN, CFG_TURN_FRAMES,
		CFG_GRAVITY, CFG_GRAVITY_ANGLE, CFG_WALL_MODE, CFG_WALLS, CFG_WALL_COUNT,
		CFG_EVENT, CFG_ORBIT_MODE, CFG_ORBIT_SPIN,
		CFG_REACT_KIND, CFG_REACT_TARGET, CFG_REACT_GROUP, CFG_REACT_VALUE,
		CFG_STEP_COUNT, CFG_STEPS,
		ECLNames.Targets.BULLETS, OrbitMode.FIXED, DEFAULT_RADIUS,
		WallMode.BOUNCE_EDGE,
		ECLNames.Steps.FOLLOW, ECLNames.Steps.GHOST, LaserManager.Kind.FOLDED, PATH_STEPS, LaserManager.FOLD_ANGLE,
		CFG_SPAWN, CFG_BOUNCE_EVENT, CFG_NEAR,
		EVENT_SIZE, BulletAreas.Param.COUNT,   # written in bullet_core.cpp: it checks they're the same
		# Then three numbers per bullet type: their edges, their hitboxes, their sheets
		BulletCatalog.EDGE.size(),
	]) + BulletCatalog.EDGE + BulletCatalog.HITBOX + BulletCatalog.CELL

# Bullets cancelled with the despawn effect, fading out (XCL FRAMES, spell end,
# player death). Its own part of GameState (an object: not saved with this one).
var waiting := WaitingVolleys.new()   # fired by the scripts, not there yet
var fades := BulletFades.new()

# Where volleys were fired this frame, for the effects (EffectsRenderer): x, y,
# type, color of each, FIRED_SHOWN at most. Not the ones fired by a bullet. Not game state
var fired_from := PackedInt32Array()
const FIRED_SHOWN := 32

# Makes the bullet pool
func _init(p_player: PlayerState) -> void:
	player = p_player
	allocate()

# Test for the C++ pool functions (version 3)
func core_pools() -> bool:
	return use_core and CORE_VERSION >= CORE_POOLS

# Simulates one frame of the bullets, in C++ or GDScript
func step() -> void:
	leave_trails()
	if is_used.find(1) == -1:
		pass   # nothing to move: the call alone costs 0.1 ms
	elif use_core and HAS_CORE and (CORE_VERSION >= CORE_TRIGGERS or not triggers_used) and (CORE_VERSION >= CORE_PATHS or paths.is_empty()):
		enemies = enemies_ref.get_ref() if enemies_ref != null else null
		ClassDB.class_call_static(&"BulletCore", &"step", self, enemies, lasers, player, Math.sin_table, Math.atan_table, CORE_CONSTANTS)
		enemies = null
	else:
		simulate()
	keep_event_values()

# What the areas do to the bullets, before they move (BulletAreas)
func apply_areas(rows: PackedInt32Array) -> void:
	if use_core and CORE_VERSION >= CORE_PATHS:
		ClassDB.class_call_static(&"BulletCore", &"apply_areas", self, rows, CORE_CONSTANTS)
	else:
		apply_areas_gd(rows)
	keep_event_values()

const TRAIL_MARGIN := 16 * GameBoard.UNIT   # bullets this far out of the field leave nothing

# Queues the trails' events, before the bullets move (EnemyManager.run_events
# fires them). In GDScript for both versions: few bullets have one
func leave_trails() -> void:
	var i := has_trail.find(1)
	while i != -1:
		if is_used[i] == 0 or generation[i] != trail_gen[i]:
			has_trail[i] = 0
		elif age[i] > 0 and age[i] % trail_every[i] == 0 and freeze[i] == 0 and delay[i] == 0 and owner[i] != -1 \
				and x_pos[i] > -TRAIL_MARGIN and x_pos[i] < GameBoard.FIELD_WIDTH + TRAIL_MARGIN \
				and y_pos[i] > -TRAIL_MARGIN and y_pos[i] < GameBoard.FIELD_HEIGHT + TRAIL_MARGIN:
			events.append_array([owner[i], owner_gen[i], trail_address[i] - 1, x_pos[i], y_pos[i],
					(angle[i] + trail_angle[i]) & GameBoard.ANGLE_MASK, trail_speed[i], trail_varies[i], color[i], i, generation[i], TRAIL_EVENT])
		i = has_trail.find(1, i + 1)

# ---------------------------------------------------------------------------
# Bullets the player can shoot down (BHP)
# ---------------------------------------------------------------------------

# The bullets that shots can hit now
func list_shootable() -> PackedInt32Array:
	var found := PackedInt32Array()
	var i := has_hp.find(1)
	while i != -1:
		if is_used[i] == 0 or generation[i] != hp_gen[i]:
			has_hp[i] = 0
		elif not is_harmless(i) and x_pos[i] >= 0 and x_pos[i] <= GameBoard.FIELD_WIDTH and y_pos[i] >= 0 and y_pos[i] <= GameBoard.FIELD_HEIGHT:
			found.append(i)
		i = has_hp.find(1, i + 1)
	return found

# Takes HP from a bullet. True if that shot it down: its death event runs at
# the next frame's events (EnemyManager.run_events)
func damage_bullet(i: int, amount: int) -> bool:
	hp[i] -= amount
	if hp[i] > 0:
		return false
	queue_event_at(i, death_event[i], 0)
	keep_event_values()
	fades.add(self, i, BulletFades.DESPAWN_FAST)
	is_used[i] = 0
	has_hp[i] = 0
	return true

# ---------------------------------------------------------------------------
# Bullets touching bullets (BTC)
# ---------------------------------------------------------------------------

const CELL_SHIFT := 13                  # the field is cut in cells of 32 px
const CELLS_X := 12                     # 384 px
const CELLS_Y := 14                     # 448 px

# Queues the events of the bullets that just touched one of the groups they
# react to. Only the bullets on the field, and only if some react
func find_touches() -> void:
	if has_touch.find(1) == -1:
		return
	if use_core and CORE_VERSION >= CORE_TOUCHES:
		ClassDB.class_call_static(&"BulletCore", &"find_touches", self, CORE_CONSTANTS)
	else:
		find_touches_gd()
	keep_event_values()

# (GDSCRIPT TWIN) of BulletCore.find_touches
func find_touches_gd() -> void:
	var movers := PackedInt32Array()    # the ones that react
	var wanted := 0
	var i := has_touch.find(1)
	while i != -1:
		if is_used[i] == 0 or generation[i] != touch_gen[i]:
			has_touch[i] = 0
		elif not is_harmless(i):
			movers.append(i)
			wanted |= touch_groups[i]
		i = has_touch.find(1, i + 1)
	if movers.is_empty():
		return
	# The bullets they may touch, by cell: first of each cell, then the next of each
	var first := PackedInt32Array()
	first.resize(CELLS_X * CELLS_Y)
	first.fill(-1)
	var slots := PackedInt32Array()
	var next := PackedInt32Array()
	var largest := 0
	i = is_used.find(1)
	while i != -1:
		if wanted & (1 << group[i]) and not is_harmless(i):
			var cx := x_pos[i] >> CELL_SHIFT
			var cy := y_pos[i] >> CELL_SHIFT
			if cx >= 0 and cx < CELLS_X and cy >= 0 and cy < CELLS_Y:
				next.append(first[cy * CELLS_X + cx])
				first[cy * CELLS_X + cx] = slots.size()
				slots.append(i)
				largest = maxi(largest, hit_radius(i))
		i = is_used.find(1, i + 1)
	for m in movers:
		var last := touching[m]
		if last != -1 and is_used[last] == 1 and generation[last] == touching_gen[m] and are_touching(m, last):
			continue
		touching[m] = -1
		var reach := hit_radius(m) + largest
		for cy in range(maxi((y_pos[m] - reach) >> CELL_SHIFT, 0), mini((y_pos[m] + reach) >> CELL_SHIFT, CELLS_Y - 1) + 1):
			for cx in range(maxi((x_pos[m] - reach) >> CELL_SHIFT, 0), mini((x_pos[m] + reach) >> CELL_SHIFT, CELLS_X - 1) + 1):
				var k := first[cy * CELLS_X + cx]
				while k != -1:
					var other := slots[k]
					# The lowest slot, whatever the cell: the same one for everybody
					if other != m and touch_groups[m] & (1 << group[other]) and (touching[m] == -1 or other < touching[m]) and are_touching(m, other):
						touching[m] = other
					k = next[k]
		if touching[m] != -1:
			touching_gen[m] = generation[touching[m]]
			queue_event_at(m, touch_event[m], touching_gen[m])
			if events.size() > 0 and events[events.size() - EVENT_SIZE + EV_BULLET] == m:
				events[events.size() - EVENT_SIZE + EV_LENGTH] = TOUCH_EVENT - touching[m]

# How many bullets are in a circle
func count_in_circle(x: int, y: int, circle_radius: int) -> int:
	fire_waiting()
	if use_core and CORE_VERSION >= CORE_TOUCHES:
		return ClassDB.class_call_static(&"BulletCore", &"count_bullets", self, x, y, circle_radius, CORE_CONSTANTS)
	var count := 0
	var i := is_used.find(1)
	while i != -1:
		var to_x := x_pos[i] - x
		var to_y := y_pos[i] - y
		count += int(to_x * to_x + to_y * to_y <= circle_radius * circle_radius)
		i = is_used.find(1, i + 1)
	return count

# Test for two bullets whose hitboxes overlap
func are_touching(a: int, b: int) -> bool:
	var x := x_pos[a] - x_pos[b]
	var y := y_pos[a] - y_pos[b]
	var r := hit_radius(a) + hit_radius(b)
	return x * x + y * y <= r * r

# Removes one bullet, fading out over `frames`
func remove(i: int, frames: int) -> void:
	fades.add(self, i, frames)
	is_used[i] = 0

# ---------------------------------------------------------------------------
# Spawning
# ---------------------------------------------------------------------------

# Spawns one bullet. cfg/row: a configuration row (see CFG_*); empty uses the defaults.
# p_owner / p_owner_gen: the enemy that fired it (for events and orbits), or -1.
# p_source / p_source_gen: the bullet whose event fired it (orbited in FOLLOW_BULLET mode), or -1.
# Returns the bullet's slot, or -1 if the pool is full.
@warning_ignore("integer_division")
# Fires one bullet with a bullet setup
func spawn(pos: Vector2i, p_angle: int, p_speed: int, cfg: PackedInt32Array = PackedInt32Array(), row: int = 0, p_owner: int = -1, p_owner_gen: int = 0, p_source: int = -1, p_source_gen: int = 0) -> int:
	# The first free slot. (ZUN's games search on from the last bullet fired
	# instead; measured here, that was 20-40% slower: bullets die roughly in
	# the order they were fired, so free slots open up near slot 0.)
	var slot := is_used.find(0)
	if slot == -1:
		return -1
	waiting.room -= 1
	if cfg.is_empty():
		cfg = DEFAULT_CFG
		row = 0
	pos = pos.clamp(-GameBoard.FARTHEST, GameBoard.FARTHEST)

	step_list[slot] = find_step_list(cfg, row)   # first: it may drop the lists that live bullets don't have
	var a := p_angle & GameBoard.ANGLE_MASK
	var offset := cfg[row + CFG_OFFSET]
	is_used[slot] = 1
	x_pos[slot] = pos.x + Math.icos(a) * offset / GameBoard.TRIG_SCALE
	y_pos[slot] = pos.y + Math.isin(a) * offset / GameBoard.TRIG_SCALE
	var r := cfg[row + CFG_RADIUS]
	if r <= 0:
		# No BHB: the type's default hitbox (BulletCatalog)
		r = BulletCatalog.hitbox_of(cfg[row + CFG_TYPE])
	radius[slot] = r
	age[slot] = 0

	type[slot] = cfg[row + CFG_TYPE]
	color[slot] = cfg[row + CFG_COLOR]
	rot_mode[slot] = cfg[row + CFG_ROT_MODE]
	rot_value[slot] = cfg[row + CFG_ROT_VALUE]

	angle[slot] = a
	speed[slot] = p_speed
	calc_velocity(slot)

	var g := cfg[row + CFG_GRAVITY]
	var ga := cfg[row + CFG_GRAVITY_ANGLE]
	gx[slot] = Math.icos(ga) * g / GRAVITY_SHIFT
	gy[slot] = Math.isin(ga) * g / GRAVITY_SHIFT
	gvx[slot] = 0
	gvy[slot] = 0

	delay[slot] = cfg[row + CFG_DELAY]
	accel[slot] = cfg[row + CFG_ACCEL]
	accel_frames[slot] = cfg[row + CFG_ACCEL_FRAMES]
	turn[slot] = cfg[row + CFG_TURN]
	turn_frames[slot] = cfg[row + CFG_TURN_FRAMES]
	wall_mode[slot] = cfg[row + CFG_WALL_MODE]
	walls[slot] = cfg[row + CFG_WALLS]
	wall_count[slot] = cfg[row + CFG_WALL_COUNT]
	react_kind[slot] = cfg[row + CFG_REACT_KIND]
	react_target[slot] = cfg[row + CFG_REACT_TARGET]
	react_group[slot] = cfg[row + CFG_REACT_GROUP]
	react_value[slot] = cfg[row + CFG_REACT_VALUE]
	if react_kind[slot] != 0 and react_target[slot] == ECLNames.Targets.BULLETS:
		bullet_reactions = true

	generation[slot] += 1
	scale[slot] = cfg[row + CFG_SCALE]
	scale_target[slot] = cfg[row + CFG_SCALE_TARGET]
	scale_frames[slot] = cfg[row + CFG_SCALE_FRAMES]
	alpha[slot] = cfg[row + CFG_ALPHA]
	alpha_target[slot] = cfg[row + CFG_ALPHA_TARGET]
	alpha_frames[slot] = cfg[row + CFG_ALPHA_FRAMES]
	spawn_frames[slot] = maxi(cfg[row + CFG_SPAWN], 0)
	if spawn_frames[slot] > 0:
		spawn_effects_used = true
	group[slot] = cfg[row + CFG_GROUP]
	freeze[slot] = 0
	owner[slot] = p_owner
	owner_gen[slot] = p_owner_gen
	event_address[slot] = cfg[row + CFG_EVENT]
	emit_timer[slot] = 0
	bounce_event[slot] = cfg[row + CFG_BOUNCE_EVENT]
	near[slot] = cfg[row + CFG_NEAR]
	if bounce_event[slot] != 0 or near[slot] > 0:
		triggers_used = true
	orbit_mode[slot] = cfg[row + CFG_ORBIT_MODE]
	parent_bullet[slot] = p_source
	parent_bullet_gen[slot] = p_source_gen
	if orbit_mode[slot] == OrbitMode.FOLLOW_BULLET and p_source == -1:
		orbit_mode[slot] = OrbitMode.FIXED   # no bullet to follow: orbit the firing point
	orbit_spin[slot] = cfg[row + CFG_ORBIT_SPIN]
	orbit_cx[slot] = pos.x
	orbit_cy[slot] = pos.y
	orbit_r[slot] = offset

	step_count[slot] = clampi(cfg[row + CFG_STEP_COUNT], 0, MAX_STEPS)
	step_index[slot] = 0
	step_timer[slot] = 0
	if needs_writing(cfg, row):
		write_extras(slot, cfg, row)
	return slot

# The number of a setup's steps in step_lists, added if they're new. Bullets
# never change their steps, so the ones fired with the same setup share them:
# a copy for each one would be more than half of a snapshot
func find_step_list(cfg: PackedInt32Array, row: int) -> int:
	var count := clampi(cfg[row + CFG_STEP_COUNT], 0, MAX_STEPS)
	if count == 0:
		return 0
	var steps := cfg.slice(row + CFG_STEPS, row + CFG_STEPS + count * STEP_SIZE)
	var found: int = step_list_numbers.get(steps, -1)
	if found != -1:
		return found
	if step_list_numbers.size() >= step_list_limit:
		drop_step_lists()
	return add_step_list(steps)

func add_step_list(steps: PackedInt32Array) -> int:
	var number := step_list_numbers.size()
	step_list_numbers[steps] = number
	step_lists.append_array(steps)
	step_lists.resize((number + 1) * MAX_STEPS * STEP_SIZE)
	return number

# Only keeps the step lists of the live bullets
func drop_step_lists() -> void:
	var old: Array = step_list_numbers.keys()   # in the order of their numbers
	var moved := {}   # old number -> new one
	step_list_numbers = {}
	step_lists = PackedInt32Array()
	var i := is_used.find(1)
	while i != -1:
		if step_count[i] > 0:
			var number := step_list[i]
			if not moved.has(number):
				moved[number] = add_step_list(old[number])
			step_list[i] = moved[number]
		i = is_used.find(1, i + 1)
	step_list_limit = maxi(STEP_LISTS, step_list_numbers.size() * 2)

# Test for a setup with something BulletCore doesn't know (values, a trail, HP, touching)
func needs_writing(cfg: PackedInt32Array, row: int) -> bool:
	return cfg[row + CFG_VALUES] == 1 or cfg[row + CFG_TRAIL] != 0 or cfg[row + CFG_HP] > 0 or cfg[row + CFG_TOUCH_GROUPS] != 0

# Gives a bullet what BulletCore doesn't know
func write_extras(slot: int, cfg: PackedInt32Array, row: int) -> void:
	if cfg[row + CFG_VALUES] == 1:
		write_values(slot, cfg, row)
	if cfg[row + CFG_TRAIL] != 0:
		has_trail[slot] = 1
		trail_gen[slot] = generation[slot]
		trail_address[slot] = cfg[row + CFG_TRAIL]
		trail_every[slot] = cfg[row + CFG_TRAIL_EVERY]
		trail_angle[slot] = cfg[row + CFG_TRAIL_ANGLE]
		trail_speed[slot] = cfg[row + CFG_TRAIL_SPEED]
		trail_varies[slot] = cfg[row + CFG_TRAIL_VARIES]
	if cfg[row + CFG_HP] > 0:
		has_hp[slot] = 1
		hp_gen[slot] = generation[slot]
		hp[slot] = cfg[row + CFG_HP]
		death_event[slot] = cfg[row + CFG_DEATH_EVENT]
	if cfg[row + CFG_TOUCH_GROUPS] != 0:
		has_touch[slot] = 1
		touch_gen[slot] = generation[slot]
		touch_groups[slot] = cfg[row + CFG_TOUCH_GROUPS]
		touch_event[slot] = cfg[row + CFG_TOUCH_EVENT]
		touching[slot] = -1

# Gives a bullet the values of its setup (BVL)
func write_values(slot: int, cfg: PackedInt32Array, row: int) -> void:
	for k in VALUE_COUNT:
		values[slot * VALUE_COUNT + k] = cfg[row + CFG_VALUES + 1 + k]

# Copies the values of the bullets whose events were just queued: some burst,
# and their slots may be taken before the events run
@warning_ignore("integer_division")
func keep_event_values() -> void:
	for e in range(event_values.size() / VALUE_COUNT, events.size() / EVENT_SIZE):
		var slot := events[e * EVENT_SIZE + EV_BULLET]
		for k in VALUE_COUNT:
			event_values.append(values[slot * VALUE_COUNT + k])

const SPAWN_MANY_CORE_FROM := 4   # Volleys this big are fired in C++: a call costs as much as 4 bullets fired in GDScript

# From here until close_waiting, the volleys of the scripts wait (WaitingVolleys)
func open_waiting() -> void:
	waiting.is_open = use_core and CORE_VERSION >= CORE_TOUCHES
	waiting.room = 0   # not counted yet

func close_waiting() -> void:
	fire_waiting()
	waiting.is_open = false

# Fires the volleys that wait
func fire_waiting() -> void:
	if waiting.count == 0:
		return
	var room := waiting.room   # spawn takes away these bullets, already counted
	if waiting.angles.size() < SPAWN_MANY_CORE_FROM:   # not worth a call
		var next := 0
		for v in waiting.count:
			var h := v * WaitingVolleys.HEAD_SIZE
			var heads := waiting.heads
			for k in heads[h + 2]:
				spawn(Vector2i(heads[h], heads[h + 1]), waiting.angles[next], waiting.speeds[next], waiting.setups, v * CFG_SIZE,
						heads[h + 3], heads[h + 4], heads[h + 5], heads[h + 6])
				next += 1
	else:
		ClassDB.class_call_static(&"BulletCore", &"spawn_volleys", self, waiting.heads, waiting.angles, waiting.speeds, waiting.setups, Math.sin_table, CORE_CONSTANTS)
	waiting.room = room
	waiting.clear()

# Fires a volley of a script: it waits if it can
func fire_volley(from: Vector2i, angles: PackedInt32Array, speeds: PackedInt32Array, cfg: PackedInt32Array, row: int, p_owner: int, p_owner_gen: int, p_source: int, p_source_gen: int) -> void:
	if p_source == -1 and fired_from.size() < FIRED_SHOWN * 4:
		fired_from.append_array(PackedInt32Array([from.x, from.y, cfg[row + CFG_TYPE], cfg[row + CFG_COLOR]]))
	if waiting.is_open:
		if waiting.add(self, from, angles, speeds, cfg, row, p_owner, p_owner_gen, p_source, p_source_gen):
			return
		fire_waiting()
	spawn_many(from, angles, speeds, cfg, row, p_owner, p_owner_gen, p_source, p_source_gen)

# Fires a whole volley
func spawn_many(from: Vector2i, angles: PackedInt32Array, speeds: PackedInt32Array, cfg: PackedInt32Array = PackedInt32Array(), row: int = 0, p_owner: int = -1, p_owner_gen: int = 0, p_source: int = -1, p_source_gen: int = 0) -> int:
	if cfg.is_empty():
		cfg = DEFAULT_CFG
		row = 0
	if use_core and HAS_CORE and angles.size() >= SPAWN_MANY_CORE_FROM \
			and (CORE_VERSION >= CORE_SPAWN_EFFECT or cfg[row + CFG_SPAWN] <= 0) \
			and (CORE_VERSION >= CORE_TRIGGERS or cfg[row + CFG_BOUNCE_EVENT] + cfg[row + CFG_NEAR] == 0):
		# BulletCore doesn't know the values, the trails and the HP: noted here are the
		# free slots it takes, the first ones
		var slots := PackedInt32Array()
		if needs_writing(cfg, row):
			var free := is_used.find(0)
			while free != -1 and slots.size() < angles.size():
				slots.append(free)
				free = is_used.find(0, free + 1)
		if is_used.find(0) == -1:
			return 0   # full
		from = from.clamp(-GameBoard.FARTHEST, GameBoard.FARTHEST)
		var spawned: int = ClassDB.class_call_static(&"BulletCore", &"spawn_many", self, from, angles, speeds, cfg, row,
				p_owner, p_owner_gen, p_source, p_source_gen, find_step_list(cfg, row), Math.sin_table, CORE_CONSTANTS)
		waiting.room -= spawned
		if spawned > 0 and cfg[row + CFG_SPAWN] > 0:
			spawn_effects_used = true
		if spawned > 0 and (cfg[row + CFG_BOUNCE_EVENT] != 0 or cfg[row + CFG_NEAR] > 0):
			triggers_used = true
		for slot in slots:
			write_extras(slot, cfg, row)
		return spawned
	for k in angles.size():
		if spawn(from, angles[k], speeds[k], cfg, row, p_owner, p_owner_gen, p_source, p_source_gen) == -1:
			return k
	return angles.size()

# Fires one bullet from a BulletSpec
func spawn_spec(pos: Vector2i, p_angle: int, p_speed: int, spec: BulletSpec, p_owner: int = -1, p_owner_gen: int = 0) -> int:
	return spawn(pos, p_angle, p_speed, spec.to_row(), 0, p_owner, p_owner_gen)

# ---------------------------------------------------------------------------
# Questions about bullets
# ---------------------------------------------------------------------------

# Test for a circle touching a bullet
func hits(px: int, py: int, r: int) -> bool:
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # Goes to the next live bullet, skipping free slots
		if i == -1:
			break
		if is_harmless(i):
			continue
		var reach := r + hit_radius(i)
		var ddx := px - x_pos[i]
		var ddy := py - y_pos[i]
		if ddx * ddx + ddy * ddy <= reach * reach:
			return true
	return false

# Test for a bullet in a group
func in_group(i: int, g: int) -> bool:
	return is_used[i] == 1 and (g == -1 or group[i] == g)

# A bullet as a Dict (for debugging)
func bullet_info(i: int) -> Dictionary:
	return {
		"used": is_used[i] == 1, "age": age[i], "generation": generation[i],
		"x": x_pos[i], "y": y_pos[i], "angle": angle[i], "speed": speed[i],
		"type": type[i], "color": color[i], "group": group[i],
		"scale": scale[i], "alpha": alpha[i], "spawn_frames": spawn_frames[i], "owner": owner[i],
		"orbit_mode": orbit_mode[i], "step": "%d/%d" % [step_index[i], step_count[i]],
	}

# ---------------------------------------------------------------------------
# Groups (X instructions): act on bullets already fired. group -1 = every bullet.
# ---------------------------------------------------------------------------

# Removes a group with the fade out
func group_cancel(g: int, frames: int) -> int:
	return fades.cancel(self, g, frames)

# Removes the bullets of a group (-1: all) whose middle is in a circle (height
# -1: `width` is its radius) or in a box turned by `box_angle`. How many
func cancel_in_area(g: int, frames: int, x: int, y: int, width: int, height: int, box_angle: int) -> int:
	fire_waiting()
	var is_circle := height < 0
	var cos_a := Math.icos(box_angle)
	var sin_a := Math.isin(box_angle)
	var half_width := width * GameBoard.TRIG_SCALE   # twice the distance is compared to it
	var half_height := height * GameBoard.TRIG_SCALE
	var count := 0
	var i := is_used.find(1)
	while i != -1:
		if g == -1 or group[i] == g:
			var to_x := x_pos[i] - x
			var to_y := y_pos[i] - y
			var is_inside := to_x * to_x + to_y * to_y <= width * width if is_circle \
					else absi(to_x * cos_a + to_y * sin_a) * 2 <= half_width and absi(to_y * cos_a - to_x * sin_a) * 2 <= half_height
			if is_inside:
				count += 1
				remove(i, frames)
		i = is_used.find(1, i + 1)
	return count

# Removes a group at once
func group_clear(g: int) -> void:
	if core_pools():
		ClassDB.class_call_static(&"BulletCore", &"group_clear", self, g, CORE_CONSTANTS)
		return
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # next live bullet (skips free slots natively)
		if i == -1:
			break
		if g == -1 or group[i] == g:
			is_used[i] = 0

# While time is stopped (STP): bullets fired meanwhile skip their spawn effect,
# which would leave them hanging invisible
func show_new() -> void:
	var i := is_used.find(1)
	while i != -1:
		if age[i] == 0 and spawn_frames[i] < Ghosts.GHOST:
			spawn_frames[i] = 0
		i = is_used.find(1, i + 1)

# Freezes a group
func group_freeze(g: int, frames: int) -> void:
	if core_pools():
		ClassDB.class_call_static(&"BulletCore", &"group_freeze", self, g, frames, CORE_CONSTANTS)
		return
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # next live bullet (skips free slots natively)
		if i == -1:
			break
		if g == -1 or group[i] == g:
			freeze[i] = maxi(frames, 0)

# Applies a step to a whole group (XSQ)
func group_step(g: int, kind: int, frames: int, a: int, b: int) -> void:
	if core_pools():
		ClassDB.class_call_static(&"BulletCore", &"group_step", self, player, g, kind, frames, a, b, Math.sin_table, Math.atan_table, CORE_CONSTANTS)
		keep_event_values()
		return
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # next live bullet (skips free slots natively)
		if i == -1:
			break
		if g != -1 and group[i] != g:
			continue
		match kind:
			ECLNames.Steps.SPEED:
				speed[i] = maxi(a, 0)
				accel_frames[i] = 0
			ECLNames.Steps.TURN:
				angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
			ECLNames.Steps.ANGLE:
				angle[i] = a & GameBoard.ANGLE_MASK
			ECLNames.Steps.AIM:
				detach_orbit(i)
				angle[i] = Math.iatan2(player.x_pos - x_pos[i], player.y_pos - y_pos[i])
				if a > 0:
					speed[i] = a
				accel_frames[i] = 0
			ECLNames.Steps.LOOK:
				set_look(i, a, b)
			ECLNames.Steps.POP:
				queue_event(i, a)
				is_used[i] = 0
				continue
			ECLNames.Steps.EMIT:
				queue_event(i, a)
			ECLNames.Steps.SIZE:
				start_tween_scale(i, a, frames)
			ECLNames.Steps.FADE:
				start_tween_alpha(i, a, frames)
			ECLNames.Steps.GHOST:
				set_ghost(i, a != 0, frames)
			ECLNames.Steps.ACCEL:
				accel[i] = a
				accel_frames[i] = frames if frames > 0 else -1
			ECLNames.Steps.CURVE:
				turn[i] = a
				turn_frames[i] = frames if frames > 0 else -1
		calc_velocity(i)
	keep_event_values()
