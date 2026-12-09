extends EnemyState
class_name EnemyControl

# ---------------------------------------------------------------------------
# What happens to enemies, outside of their scripts' control flow: spawning
# and deleting, movement, shooting, damage and death, stages, spell cards and
# screen effects, sound. The script instructions (EclActions) call these.
# ---------------------------------------------------------------------------


# ---------------------------------------------------------------------------
# Spawning and deleting
# ---------------------------------------------------------------------------

# Default item drops
const DROP_POWER := 1
const DROP_POINTS := 1
const BOSS_DROP_POWER := 6
const BOSS_DROP_POINTS := 10

# Spawns one enemy
func spawn(p_pos: Vector2i, p_hp: int, p_angle: int, p_radius: int, p_speed: int, p_is_boss: bool = false) -> int:
	var slot := is_used.find(0)
	if slot == -1:
		return -1
	is_used[slot] = 1
	x_pos[slot] = p_pos.x
	y_pos[slot] = p_pos.y
	hp[slot] = p_hp
	radius[slot] = p_radius
	is_boss[slot] = int(p_is_boss)
	age[slot] = 0
	hp_max[slot] = p_hp
	mortal[slot] = int(p_hp > 0)
	dying[slot] = 0
	death_label[slot] = -1
	clear_thresholds(slot)
	clear_player_code(slot)
	bar_cards[slot] = 0
	sprite[slot] = 0
	portrait[slot] = -1
	kinds[slot] = 0
	role[slot] = Role.ENEMY
	touch_label[slot] = -1
	is_touched[slot] = 0
	draw_label[slot] = -1
	shot_label[slot] = -1
	shot_damage[slot] = 0
	wall_width[slot] = 0
	wall_height[slot] = 0
	is_anchored[slot] = 0
	is_stage[slot] = 0
	entered[slot] = 0
	# Default drops (EIT changes them): a boss phase drops more
	drop_power[slot] = BOSS_DROP_POWER if p_is_boss else DROP_POWER
	drop_points[slot] = BOSS_DROP_POINTS if p_is_boss else DROP_POINTS
	drop_pieces[slot] = 0

	parent[slot] = -1
	parent_gen[slot] = 0
	generation[slot] += 1

	set_velocity(slot, p_angle, p_speed)
	dx[slot] = 0
	dy[slot] = 0
	bound_x1[slot] = 0
	bound_y1[slot] = 0
	bound_x2[slot] = GameBoard.FIELD_WIDTH
	bound_y2[slot] = GameBoard.FIELD_HEIGHT

	scripts[slot] = -1
	stop_threads(slot)
	clear_shared_vars(slot)
	return slot

# Gives an enemy a script
func set_ecl_script(enemy: int, script_value: int, start: int = 0, source: int = -1) -> void:
	scripts[enemy] = script_value
	stop_threads(enemy)
	clear_shared_vars(enemy)
	start_thread(enemy, start, source)

# Deletes an enemy and its slaves
func delete_enemy(enemy: int) -> void:
	is_used[enemy] = 0
	if is_boss[enemy] and spell_active:
		end_spell()
	delete_slaves(enemy)

# Deletes an enemy's slaves
func delete_slaves(enemy: int) -> void:
	for i in GameBoard.MAX_ENEMIES:
		if is_used[i] and parent[i] == enemy and parent_gen[i] == generation[enemy]:
			delete_enemy(i)

# Ends the spell card
func end_spell() -> void:
	spell_active = false
	spell_name = ""
	spell_type = ECLParser.CardTypes.REGULAR
	spell_frames = 0
	spell_timer = 0
	clear_alarms()

# Dissolve Spell: the card ends as if the boss had been shot down: its HP
# falls to the end of this attack (the next threshold, or 0), so what comes
# after the card runs (EDT / ETH, Card.on_end)
func dissolve_spell() -> void:
	end_spell()
	for i in GameBoard.MAX_ENEMIES:
		if is_used[i] and is_boss[i] and not is_stage[i] and dying[i] == 0:
			mortal[i] = 1   # also a boss that was never given HP
			hp[i] = mini(hp[i], next_attack_hp(i))

# Spawns an enemy running another script (ESP / EBS)
func spawn_scripted(packed: int, pos: Vector2i, p_hp: int, params: Array[int], boss: bool) -> int:
	@warning_ignore("integer_division")
	var script_id := packed / ECLParser.SCRIPT_SHIFT
	var start := packed % ECLParser.SCRIPT_SHIFT
	var e := spawn(pos, p_hp, 0, CHILD_RADIUS, 0, boss)
	if e == -1:
		push_error("ECL: no free enemy slot (max %d)" % GameBoard.MAX_ENEMIES)
		return -1
	set_ecl_script(e, script_id, start)
	for p in mini(params.size(), CHILD_PARAMS):
		variables[e * SHARED_VARS + p] = params[p]
	return e

# ---------------------------------------------------------------------------
# Damage and death
# ---------------------------------------------------------------------------

# Test for an enemy that can be shot
func is_hittable(enemy: int) -> bool:
	return is_used[enemy] == 1 and (mortal[enemy] == 1 or shot_label[enemy] >= 0) and dying[enemy] == 0 and radius[enemy] > 0

# Test for an enemy that takes damage: a boss doesn't during a timeout card
# (it still hurts to touch), and nobody does while they talk
func can_be_shot(enemy: int) -> bool:
	return is_hittable(enemy) and not dialogue.stops_game() and not (is_survival() and is_boss[enemy] == 1)

# Test for a timeout card: captured by surviving it
func is_survival() -> bool:
	return spell_type == ECLParser.CardTypes.TIMEOUT

# Test for a Last Word: no timer, no bombs, and a hit ends it
func is_last_word() -> bool:
	return spell_type == ECLParser.CardTypes.LAST_WORD

# First enemy touching a circle
func enemy_at(x: int, y: int, r: int) -> int:
	var i := -1
	while true:
		i = is_used.find(1, i + 1)
		if i == -1:
			break
		if not is_hittable(i) or role[i] != Role.ENEMY:   # objects and items don't hurt
			continue
		var ddx := x_pos[i] - x
		var ddy := y_pos[i] - y
		var reach := radius[i] + r
		if ddx * ddx + ddy * ddy <= reach * reach:
			return i
	return -1

# Damages an enemy
func damage(enemy: int, amount: int) -> void:
	if can_be_shot(enemy):
		hp[enemy] -= amount
		if shot_label[enemy] >= 0:
			shot_damage[enemy] += amount

# Kills an enemy (runs its death code if it has one)
func kill(enemy: int) -> void:
	kills.append_array([x_pos[enemy], y_pos[enemy], drop_power[enemy], drop_points[enemy], is_boss[enemy], drop_pieces[enemy]])
	delete_slaves(enemy)
	if death_label[enemy] < 0:
		delete_enemy(enemy)
		return
	dying[enemy] = 1
	stop_threads(enemy)
	clear_player_code(enemy)
	start_thread(enemy, death_label[enemy])

# HP where the enemy's next attack starts: its next threshold that isn't quiet, or 0
func next_attack_hp(enemy: int) -> int:
	for k in range(enemy * MAX_THRESHOLDS, (enemy + 1) * MAX_THRESHOLDS):
		if threshold_label[k] >= 0 and threshold_quiet[k] == 0:
			return threshold_hp[k]
	return 0

# Which threshold counts when the HP fell past several at once: the first one
# that isn't quiet (the next attack), or else the last
func reached_threshold(enemy: int) -> int:
	var base := enemy * MAX_THRESHOLDS
	var k := 0
	while threshold_quiet[base + k] == 1 and k + 1 < MAX_THRESHOLDS \
			and threshold_label[base + k + 1] >= 0 and hp[enemy] <= threshold_hp[base + k + 1]:
		k += 1
	return k

# The HP fell to threshold number `reached`: its code runs alone (the next
# boss phase, or an on_hp). The thresholds before it are skipped
func cross_threshold(enemy: int, reached := 0) -> void:
	var base := enemy * MAX_THRESHOLDS
	var label := threshold_label[base + reached]
	var quiet := threshold_quiet[base + reached] == 1
	for k in MAX_THRESHOLDS:   # the next thresholds move up
		var from := k + reached + 1
		var there := from < MAX_THRESHOLDS
		threshold_hp[base + k] = threshold_hp[base + from] if there else 0
		threshold_label[base + k] = threshold_label[base + from] if there else -1
		threshold_quiet[base + k] = threshold_quiet[base + from] if there else 0
	if quiet:
		stop_threads(enemy)
		start_thread(enemy, label)
		return
	kills.append_array([x_pos[enemy], y_pos[enemy], drop_power[enemy], drop_points[enemy], is_boss[enemy], drop_pieces[enemy]])
	delete_slaves(enemy)
	stop_threads(enemy)
	clear_player_code(enemy)   # the next attack has its own
	start_thread(enemy, label)

# Forgets the code an enemy runs when something happens to the player (EPL), and on messages (EMS)
func clear_player_code(enemy: int) -> void:
	draw_label[enemy] = -1
	for k in PLAYER_EVENTS:
		player_label[enemy * PLAYER_EVENTS + k] = -1
		player_task[enemy * PLAYER_EVENTS + k] = 0
	for k in MAX_MESSAGES:
		message_label[enemy * MAX_MESSAGES + k] = -1

# Starts the code waiting for what just happened to the player (EPL)
func run_player_code() -> void:
	var i := is_used.find(1)
	while i != -1:
		for k in PLAYER_EVENTS:
			var slot := i * PLAYER_EVENTS + k
			if player_events & (1 << k) != 0 and player_label[slot] >= 0 and find_task(i, player_task[slot]) == -1:
				player_task[slot] = task_number(start_thread(i, player_label[slot]))
		i = is_used.find(1, i + 1)
	player_events = 0

# The messages sent during the last frame are heard: starts the code waiting
# for them (EMS). The enemies that come in during this frame don't hear them
func run_message_code() -> void:
	messages = next_messages
	next_messages = PackedInt32Array()
	if messages.is_empty():
		return
	var i := is_used.find(1)
	while i != -1:
		for k in range(i * MAX_MESSAGES, (i + 1) * MAX_MESSAGES):
			if message_label[k] >= 0 and message_wanted[k] in messages:
				start_thread(i, message_label[k])
		i = is_used.find(1, i + 1)

# Starts the code of what the player touches (once each time) and of what was
# shot. An item is picked up
func run_touch_code() -> void:
	var can_touch := player.state == PlayerState.State.ALIVE
	var i := is_used.find(1)
	while i != -1:
		if shot_damage[i] > 0:
			if shot_label[i] >= 0 and dying[i] == 0:
				var t := start_thread(i, shot_label[i])
				if t != -1:
					t_vars[t * LOCAL_VARS] = shot_damage[i]
			shot_damage[i] = 0
		if (touch_label[i] >= 0 or role[i] == Role.ITEM) and dying[i] == 0:
			var to_x := player.x_pos - x_pos[i]
			var to_y := player.y_pos - y_pos[i]
			var reach := radius[i] + player.hitbox_radius
			var touches := can_touch and to_x * to_x + to_y * to_y <= reach * reach
			if not touches and wall_width[i] > 0 and can_touch:   # a wall keeps the player out: touching its sides counts
				@warning_ignore("integer_division")
				touches = absi(to_x) <= wall_width[i] / 2 + TerrainState.PLAYER_SIZE and absi(to_y) <= wall_height[i] / 2 + TerrainState.PLAYER_SIZE
			if touches and is_touched[i] == 0:
				if role[i] == Role.ITEM:
					pick_up(i)
				else:
					start_thread(i, touch_label[i])
			is_touched[i] = int(touches)
		i = is_used.find(1, i + 1)

# An item is picked up: its on_collect runs alone, then it's gone
func pick_up(enemy: int) -> void:
	play_sound(ECLParser.Sounds.ITEM)
	if touch_label[enemy] < 0:
		delete_enemy(enemy)
		return
	dying[enemy] = 1
	sprite[enemy] = -1
	stop_threads(enemy)
	clear_player_code(enemy)
	start_thread(enemy, touch_label[enemy])

# Something on the map came close to the field (TerrainState)
func bring_in_from_map(packed: int, pos: Vector2i, p_hp: int) -> void:
	var e := spawn_scripted(packed, pos, p_hp, [], false)
	if e == -1:
		return
	is_anchored[e] = 1
	prepare(e)

# Runs the start of its script right away (EclActions.run_setup)
func prepare(_enemy: int) -> void:
	pass

# The camera moved: it's carried with everything it was going to
func carry(enemy: int, by: Vector2i) -> void:
	x_pos[enemy] -= by.x
	y_pos[enemy] -= by.y
	move_start_x[enemy] -= by.x
	move_start_y[enemy] -= by.y
	if move_mode[enemy] != Move.SHAPE:
		move_c1x[enemy] -= by.x
		move_c1y[enemy] -= by.y
	move_c2x[enemy] -= by.x
	move_c2y[enemy] -= by.y
	move_target_x[enemy] -= by.x
	move_target_y[enemy] -= by.y
	orbit_cx[enemy] -= by.x
	orbit_cy[enemy] -= by.y

# An item pops up, falls, and flies to the player like the others (Items)
@warning_ignore("integer_division")
func move_item(i: int) -> void:
	var to_x := player.x_pos - x_pos[i]
	var to_y := player.y_pos - y_pos[i]
	var reach: int = Items.ATTRACT_RADIUS_FOCUS if player.is_focus else Items.ATTRACT_RADIUS
	var is_pulled := player.y_pos < player.rule[ECLParser.Rules.COLLECT_LINE] or player.collect_timer > 0 or to_x * to_x + to_y * to_y <= reach * reach
	if player.state == PlayerState.State.ALIVE and is_pulled:
		var distance := maxi(Math.isqrt(to_x * to_x + to_y * to_y), 1)
		var flight := mini(Items.FLY_SPEED, distance)
		dx[i] = to_x * flight / distance
		dy[i] = to_y * flight / distance
		speed[i] = 0
		return
	speed[i] = mini(speed[i] + Items.GRAVITY, Items.FALL_SPEED)
	dx[i] = 0
	dy[i] = speed[i]

# Clears an enemy's thresholds
func clear_thresholds(enemy: int) -> void:
	for k in MAX_THRESHOLDS:
		threshold_hp[enemy * MAX_THRESHOLDS + k] = 0
		threshold_label[enemy * MAX_THRESHOLDS + k] = -1
		threshold_quiet[enemy * MAX_THRESHOLDS + k] = 0

# Adds a threshold, highest HP first
func add_threshold(enemy: int, at_hp: int, label: int, quiet := false) -> void:
	var base := enemy * MAX_THRESHOLDS
	if threshold_label[base + MAX_THRESHOLDS - 1] >= 0:
		push_error("ETH (on_hp): more than %d thresholds on one bar" % MAX_THRESHOLDS)
		return
	var k := MAX_THRESHOLDS - 1
	while k > 0 and (threshold_label[base + k - 1] < 0 or threshold_hp[base + k - 1] < at_hp):
		if threshold_label[base + k - 1] >= 0:
			threshold_hp[base + k] = threshold_hp[base + k - 1]
			threshold_label[base + k] = threshold_label[base + k - 1]
			threshold_quiet[base + k] = threshold_quiet[base + k - 1]
		k -= 1
	threshold_hp[base + k] = at_hp
	threshold_label[base + k] = label
	threshold_quiet[base + k] = int(quiet)

# Forgets the code waiting for a time (ETT): a new timer, or its end
func clear_alarms() -> void:
	alarm_time.clear()
	alarm_label.clear()

# Adds code to run when the timer falls to a time, the most time left first
func add_alarm(enemy: int, time: int, label: int) -> void:
	if alarm_time.size() >= MAX_ALARMS:
		push_error("ETT (on_time_left): more than %d at once" % MAX_ALARMS)
		return
	var k := 0
	while k < alarm_time.size() and alarm_time[k] >= time:
		k += 1
	alarm_time.insert(k, time)
	alarm_label.insert(k, label)
	alarm_enemy = enemy_number(enemy)

# The timer fell to the first time: its code runs alone, like a quiet threshold
func run_alarm(enemy: int) -> void:
	var label := alarm_label[0]
	alarm_time.remove_at(0)
	alarm_label.remove_at(0)
	stop_threads(enemy)
	start_thread(enemy, label)

# ---------------------------------------------------------------------------
# Stages
# ---------------------------------------------------------------------------

# Starts a stage script
func start_stage(path: String) -> bool:
	var id := ECLParser.load_ecl(path)
	if id == -1:
		return false
	return start_stage_script(id * ECLParser.SCRIPT_SHIFT)

# The same from a script already loaded: its number and where it starts
@warning_ignore("integer_division")
func start_stage_script(packed: int) -> bool:
	var e := spawn(Vector2i.ZERO, 0, 0, 0, 0)
	if e == -1:
		return false
	stage_script = packed
	is_stage[e] = 1
	sprite[e] = -1
	set_ecl_script(e, packed / ECLParser.SCRIPT_SHIFT, packed % ECLParser.SCRIPT_SHIFT)
	stage_enemy = e
	stage_gen = generation[e]
	return true

# Test for the end of the stage
func stage_finished() -> bool:
	if stage_enemy == -1:
		return false
	return is_used[stage_enemy] == 0 or generation[stage_enemy] != stage_gen or not has_threads(stage_enemy)

# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

# Moves at an angle and speed
func set_velocity(enemy: int, move_angle: int, move_speed: int) -> void:
	move_mode[enemy] = Move.VELOCITY
	angle[enemy] = move_angle & GameBoard.ANGLE_MASK
	speed[enemy] = move_speed
	turn[enemy] = 0
	accel[enemy] = 0

# Moves to a spot over some frames
func start_move(enemy: int, target_x: int, target_y: int, frames: int, easing: int) -> void:
	move_mode[enemy] = Move.EASE
	move_start_x[enemy] = x_pos[enemy]
	move_start_y[enemy] = y_pos[enemy]
	move_target_x[enemy] = target_x
	move_target_y[enemy] = target_y
	move_total_frames[enemy] = maxi(frames, 1)
	move_elapsed_frames[enemy] = 0
	move_easing[enemy] = easing

# Moves along a cubic Bezier curve from here to (x3, y3), pulled toward the
# control points (x1, y1) and (x2, y2): MOV's easing, on a curve
func start_curve_move(enemy: int, x1: int, y1: int, x2: int, y2: int, x3: int, y3: int, frames: int, easing: int) -> void:
	start_move(enemy, x3, y3, frames, easing)
	move_mode[enemy] = Move.CURVE
	move_c1x[enemy] = x1
	move_c1y[enemy] = y1
	move_c2x[enemy] = x2
	move_c2y[enemy] = y2

# Moves along a CRV curve (see Shape), shifted to start where the enemy is
func start_shape_move(enemy: int, shape: PackedInt32Array, frames: int, easing: int) -> void:
	var ends := shape_points(enemy, shape, [shape[Shape.START], shape[Shape.END]])
	start_move(enemy, x_pos[enemy] + ends[2] - ends[0], y_pos[enemy] + ends[3] - ends[1], frames, easing)
	move_mode[enemy] = Move.SHAPE
	move_c1x[enemy] = ends[0]
	move_c1y[enemy] = ends[1]
	for k in CURVE_SIZE:
		move_shape[enemy * CURVE_SIZE + k] = shape[k]

# The points of a CRV curve at some values of t: [x, y, x, y...] (EclVM)
@warning_ignore("unused_parameter")
func shape_points(enemy: int, shape: PackedInt32Array, times: PackedInt32Array) -> PackedInt32Array:
	return PackedInt32Array()

# A point of a cubic Bezier curve at progress t (0 to TRIG_SCALE; easings may
# overshoot a little), by repeated in-betweens (de Casteljau): no big
# products, so no overflow
@warning_ignore("integer_division")
static func bezier_point(a: int, b: int, c: int, d: int, t: int) -> int:
	var s := GameBoard.TRIG_SCALE
	var ab := a + (b - a) * t / s
	var bc := b + (c - b) * t / s
	var cd := c + (d - c) * t / s
	var abc := ab + (bc - ab) * t / s
	var bcd := bc + (cd - bc) * t / s
	return abc + (bcd - abc) * t / s

# Orbits a point or the parent
func start_orbit(enemy: int, mode: int, cx: int, cy: int, orbit_r: int, start_angle: int, spin: int, radius_speed: int) -> void:
	move_mode[enemy] = mode
	orbit_cx[enemy] = cx
	orbit_cy[enemy] = cy
	orbit_radius[enemy] = orbit_r
	orbit_angle[enemy] = start_angle & GameBoard.ANGLE_MASK
	orbit_speed[enemy] = spin
	orbit_radius_speed[enemy] = radius_speed

@warning_ignore("integer_division")
# Simulates one frame of an enemy's movement
func update_movement(i: int) -> void:
	match move_mode[i]:
		Move.VELOCITY:
			if turn[i] != 0 or accel[i] != 0:
				angle[i] = (angle[i] + turn[i]) & GameBoard.ANGLE_MASK
				speed[i] += accel[i]
				if accel[i] < 0 and speed[i] < 0:
					speed[i] = 0
					accel[i] = 0
			var velocity := Math.velocity(angle[i], speed[i])
			dx[i] = velocity.x
			dy[i] = velocity.y

		Move.EASE:
			move_elapsed_frames[i] += 1
			var progress := Math.easing(move_elapsed_frames[i], move_total_frames[i], move_easing[i])
			var target_x: int = move_start_x[i] + (move_target_x[i] - move_start_x[i]) * progress / GameBoard.TRIG_SCALE
			var target_y: int = move_start_y[i] + (move_target_y[i] - move_start_y[i]) * progress / GameBoard.TRIG_SCALE
			dx[i] = target_x - x_pos[i]
			dy[i] = target_y - y_pos[i]
			if move_elapsed_frames[i] >= move_total_frames[i]:
				set_velocity(i, angle[i], 0)

		Move.CURVE:
			move_elapsed_frames[i] += 1
			var t := Math.easing(move_elapsed_frames[i], move_total_frames[i], move_easing[i])
			dx[i] = bezier_point(move_start_x[i], move_c1x[i], move_c2x[i], move_target_x[i], t) - x_pos[i]
			dy[i] = bezier_point(move_start_y[i], move_c1y[i], move_c2y[i], move_target_y[i], t) - y_pos[i]
			if move_elapsed_frames[i] >= move_total_frames[i]:
				set_velocity(i, angle[i], 0)

		Move.SHAPE:
			move_elapsed_frames[i] += 1
			var t := Math.easing(move_elapsed_frames[i], move_total_frames[i], move_easing[i])
			var shape := move_shape.slice(i * CURVE_SIZE, (i + 1) * CURVE_SIZE)
			var at := shape_points(i, shape, [shape[Shape.START] + (shape[Shape.END] - shape[Shape.START]) * t / GameBoard.TRIG_SCALE])
			dx[i] = move_start_x[i] + at[0] - move_c1x[i] - x_pos[i]
			dy[i] = move_start_y[i] + at[1] - move_c1y[i] - y_pos[i]
			if move_elapsed_frames[i] >= move_total_frames[i]:
				set_velocity(i, angle[i], 0)

		Move.ORBIT, Move.ORBIT_PARENT:
			if move_mode[i] == Move.ORBIT_PARENT and has_parent(i):
				orbit_cx[i] = x_pos[parent[i]]
				orbit_cy[i] = y_pos[parent[i]]
			var target_x: int = orbit_cx[i] + Math.icos(orbit_angle[i]) * orbit_radius[i] / GameBoard.TRIG_SCALE
			var target_y: int = orbit_cy[i] + Math.isin(orbit_angle[i]) * orbit_radius[i] / GameBoard.TRIG_SCALE
			dx[i] = target_x - x_pos[i]
			dy[i] = target_y - y_pos[i]
			orbit_angle[i] = (orbit_angle[i] + orbit_speed[i]) & GameBoard.ANGLE_MASK
			orbit_radius[i] = maxi(orbit_radius[i] + orbit_radius_speed[i], 0)

		Move.ITEM:
			move_item(i)

	x_pos[i] += dx[i]
	y_pos[i] += dy[i]

# ---------------------------------------------------------------------------
# Shots (all use the current thread's bullet settings)
# ---------------------------------------------------------------------------

# Fires one bullet
func fire(enemy: int, from: Vector2i, bullet_angle: int, bullet_speed: int) -> void:
	var random_angle := get_cfg(BulletManager.CFG_RANDOM_ANGLE)
	if random_angle > 0:
		bullet_angle += random_range(-random_angle, random_angle)
	var random_speed := get_cfg(BulletManager.CFG_RANDOM_SPEED)
	if random_speed > 0:
		bullet_speed = maxi(bullet_speed + random_range(-random_speed, random_speed), 0)
	bullet_manager.spawn(from, bullet_angle, bullet_speed, bullet_cfg, cur * CFG, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])
	if t_mirror[cur] > 0:
		bullet_manager.spawn(mirror_point(enemy, from), mirror_angle(bullet_angle), bullet_speed, mirror_cfg(), 0, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])

# Fires a volley
func fire_many(enemy: int, from: Vector2i, angles: PackedInt32Array, speeds: PackedInt32Array) -> void:
	var random_angle := get_cfg(BulletManager.CFG_RANDOM_ANGLE)
	var random_speed := get_cfg(BulletManager.CFG_RANDOM_SPEED)
	if random_angle > 0 or random_speed > 0:
		for k in angles.size():
			if random_angle > 0:
				angles[k] += random_range(-random_angle, random_angle)
			if random_speed > 0:
				speeds[k] = maxi(speeds[k] + random_range(-random_speed, random_speed), 0)
	bullet_manager.spawn_many(from, angles, speeds, bullet_cfg, cur * CFG, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])
	if t_mirror[cur] > 0:
		for k in angles.size():
			angles[k] = mirror_angle(angles[k])
		bullet_manager.spawn_many(mirror_point(enemy, from), angles, speeds, mirror_cfg(), 0, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])

# ---------------------------------------------------------------------------
# Mirrored shots (MIR): flipped left to right around the enemy
# ---------------------------------------------------------------------------

# An angle, flipped
@warning_ignore("integer_division")
static func mirror_angle(a: int) -> int:
	return (GameBoard.ANGLE_UNIT / 2 - a) & GameBoard.ANGLE_MASK

# A place, flipped around the enemy (in a bullet event: around the bullet)
func mirror_point(enemy: int, at: Vector2i) -> Vector2i:
	return Vector2i(2 * (t_origin_x[cur] if t_has_origin[cur] else x_pos[enemy]) - at.x, at.y)

# The thread's bullet setup, flipped: what turns turns the other way
func mirror_cfg() -> PackedInt32Array:
	var cfg := bullet_cfg.slice(cur * CFG, cur * CFG + CFG)
	for key in [BulletManager.CFG_TURN, BulletManager.CFG_ORBIT_SPIN, BulletManager.CFG_TRAIL_ANGLE]:
		cfg[key] = -cfg[key]
	cfg[BulletManager.CFG_GRAVITY_ANGLE] = mirror_angle(cfg[BulletManager.CFG_GRAVITY_ANGLE])
	match cfg[BulletManager.CFG_ROT_MODE]:
		ECLParser.Rotation.FIXED:
			cfg[BulletManager.CFG_ROT_VALUE] = mirror_angle(cfg[BulletManager.CFG_ROT_VALUE])
		ECLParser.Rotation.AIMED:
			cfg[BulletManager.CFG_ROT_VALUE] = -cfg[BulletManager.CFG_ROT_VALUE]
		ECLParser.Rotation.SPIN:
			cfg[BulletManager.CFG_ROT_MODE] = ECLParser.Rotation.SPIN_R
		ECLParser.Rotation.SPIN_R:
			cfg[BulletManager.CFG_ROT_MODE] = ECLParser.Rotation.SPIN
	var walls := cfg[BulletManager.CFG_WALLS]
	if (walls & ECLParser.Walls.SIDES) in [ECLParser.Walls.LEFT, ECLParser.Walls.RIGHT]:
		cfg[BulletManager.CFG_WALLS] = walls ^ ECLParser.Walls.SIDES
	for s in cfg[BulletManager.CFG_STEP_COUNT]:
		var step := BulletManager.CFG_STEPS + s * BulletManager.STEP_SIZE
		match cfg[step]:
			ECLParser.Steps.CURVE, ECLParser.Steps.TURN:
				cfg[step + 2] = -cfg[step + 2]
			ECLParser.Steps.ANGLE:
				cfg[step + 2] = mirror_angle(cfg[step + 2])
			ECLParser.Steps.FOLLOW:
				cfg[step + 3] = -cfg[step + 3]
	return cfg

@warning_ignore("integer_division")
# Fires a ring
func fire_ring(enemy: int, amount: int, offset: int, bullet_speed: int) -> void:
	if amount <= 0:
		return
	var angles := PackedInt32Array()
	var speeds := PackedInt32Array()
	angles.resize(amount)
	speeds.resize(amount)
	for n in amount:
		angles[n] = n * GameBoard.ANGLE_UNIT / amount + offset
		speeds[n] = bullet_speed
	fire_many(enemy, Vector2i(origin_x(enemy), origin_y(enemy)), angles, speeds)

@warning_ignore("integer_division")
# Fires a fan
func fire_fan(enemy: int, amount: int, center: int, spread: int, bullet_speed: int) -> void:
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	if amount == 1:
		fire(enemy, from, center, bullet_speed)
	elif amount > 1:
		var first := center - spread / 2
		var angles := PackedInt32Array()
		var speeds := PackedInt32Array()
		angles.resize(amount)
		speeds.resize(amount)
		for n in amount:
			angles[n] = first + n * spread / (amount - 1)
			speeds[n] = bullet_speed
		fire_many(enemy, from, angles, speeds)

# Fires the outline of a polygon (corners = 1 a point) or a star (2: an outer
# one, then an inner one, at inner / 256 of it). Each bullet's speed is its
# distance to the center, so the shape grows and stays sharp
@warning_ignore("integer_division")
func fire_outline(enemy: int, points: int, per_side: int, start: int, corner_speed: int, inner: int, corners: int) -> void:
	var sides := points * corners
	if points <= 0 or per_side <= 0:
		return
	var angles := PackedInt32Array()
	var speeds := PackedInt32Array()
	for side in sides:
		var a := outline_corner(side, sides, corners, start, corner_speed, inner)
		var b := outline_corner(side + 1, sides, corners, start, corner_speed, inner)
		for n in per_side:
			var x := a.x + (b.x - a.x) * n / per_side
			var y := a.y + (b.y - a.y) * n / per_side
			angles.append(Math.iatan2(x, y))
			speeds.append(Math.isqrt(x * x + y * y) / OUTLINE_DETAIL)
	fire_many(enemy, Vector2i(origin_x(enemy), origin_y(enemy)), angles, speeds)

const OUTLINE_DETAIL := 64   # corners are measured this much finer than units: slow shapes stay straight

# Corner number k of an outline, as a velocity times OUTLINE_DETAIL
@warning_ignore("integer_division")
func outline_corner(k: int, sides: int, corners: int, start: int, corner_speed: int, inner: int) -> Vector2i:
	var length := corner_speed * OUTLINE_DETAIL
	if corners == 2 and k % 2 == 1:
		length = length * inner / BulletManager.NORMAL_SCALE
	var a := start + k * GameBoard.ANGLE_UNIT / sides
	return Vector2i(Math.icos(a) * length / GameBoard.TRIG_SCALE, Math.isin(a) * length / GameBoard.TRIG_SCALE)

# Fires a wall: bullets on a line across their direction, but around the gap
@warning_ignore("integer_division")
func fire_wall(enemy: int, amount: int, direction: int, wall_width: int, bullet_speed: int, gap: int, gap_at: Vector2i) -> void:
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	var along := Vector2i(Math.icos(direction - GameBoard.QUARTER_TURN), Math.isin(direction - GameBoard.QUARTER_TURN))
	# Where the gap is on the line, from its middle
	var hole := ((gap_at.x - from.x) * along.x + (gap_at.y - from.y) * along.y) / GameBoard.TRIG_SCALE
	for n in amount:
		var at := wall_width * n / (amount - 1) - wall_width / 2 if amount > 1 else 0
		if absi(at - hole) * 2 >= gap:
			fire(enemy, from + Vector2i(along.x * at / GameBoard.TRIG_SCALE, along.y * at / GameBoard.TRIG_SCALE), direction, bullet_speed)

# ---------------------------------------------------------------------------
# Curves (BEZ, CRV, SPC)
# ---------------------------------------------------------------------------

const CURVE_STEPS := 64   # straight pieces the curve is measured with (more = more even spacing)
const SHAPE_STEPS := 128  # the same for a CRV, which can turn more
const MAX_SAMPLES := 64   # curves kept in shape_samples

# CRV curves already measured: a curve only depends on its values, so this
# changes nothing but the time it takes (NOT in the game state)
var shape_samples := {}

# The thread's CRV curve, measured like sample_curve
func sample_shape(enemy: int) -> Array:
	return measure_shape(enemy, t_curve.slice(cur * CURVE_SIZE, (cur + 1) * CURVE_SIZE))

# A curve that a label computes (its Shape values), measured
@warning_ignore("integer_division")
func measure_shape(enemy: int, shape: PackedInt32Array) -> Array:
	var key := [level, shape]
	if not shape_samples.has(key):
		var times := PackedInt32Array()
		for k in SHAPE_STEPS + 1:
			times.append(shape[Shape.START] + (shape[Shape.END] - shape[Shape.START]) * k / SHAPE_STEPS)
		var points := shape_points(enemy, shape, times)
		var xs := PackedInt32Array()
		var ys := PackedInt32Array()
		for k in SHAPE_STEPS + 1:
			xs.append(points[2 * k])
			ys.append(points[2 * k + 1])
		if shape_samples.size() >= MAX_SAMPLES:
			shape_samples.clear()
		shape_samples[key] = measure_curve(xs, ys)
	return shape_samples[key]

# A curve from its points: [xs, ys, the length along it at each point, the
# distance of its farthest point]
static func measure_curve(xs: PackedInt32Array, ys: PackedInt32Array) -> Array:
	var lengths := PackedInt32Array([0])
	var far := 0
	for k in xs.size():
		far = maxi(far, Math.isqrt(xs[k] * xs[k] + ys[k] * ys[k]))
		if k > 0:
			var lx := xs[k] - xs[k - 1]
			var ly := ys[k] - ys[k - 1]
			lengths.append(lengths[k - 1] + Math.isqrt(lx * lx + ly * ly))
	return [xs, ys, lengths, far]

# The thread's BEZ curve as CURVE_STEPS + 1 points, measured (from where it fires)
func sample_curve(_enemy: int) -> Array:
	return sample_bezier(t_curve.slice(cur * CURVE_SIZE, (cur + 1) * CURVE_SIZE))

# A cubic Bezier from its 4 points (x y), measured
@warning_ignore("integer_division")
static func sample_bezier(p: PackedInt32Array) -> Array:
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	xs.resize(CURVE_STEPS + 1)
	ys.resize(CURVE_STEPS + 1)
	var s := CURVE_STEPS
	var cube := s * s * s
	for k in CURVE_STEPS + 1:
		var u := s - k
		# Bernstein weights (sum: s^3)
		var w0 := u * u * u
		var w1 := 3 * u * u * k
		var w2 := 3 * u * k * k
		var w3 := k * k * k
		xs[k] = (w0 * p[0] + w1 * p[2] + w2 * p[4] + w3 * p[6]) / cube
		ys[k] = (w0 * p[1] + w1 * p[3] + w2 * p[5] + w3 * p[7]) / cube
	return measure_curve(xs, ys)

# Adds a step to the bullet setup (BSQ)
func add_step(kind: int, frames: int, a: int, b: int) -> void:
	var count := get_cfg(BulletManager.CFG_STEP_COUNT)
	if count >= BulletManager.MAX_STEPS:
		push_error("ECL: too many BSQ steps (max %d), use BRS to clear them" % BulletManager.MAX_STEPS)
		return
	var base := BulletManager.CFG_STEPS + count * BulletManager.STEP_SIZE
	set_cfg(base, kind)
	set_cfg(base + 1, frames)
	set_cfg(base + 2, a)
	set_cfg(base + 3, b)
	set_cfg(BulletManager.CFG_STEP_COUNT, count + 1)

# Adds a FOLLOW step: a measured curve, as a path
func add_path_step(curve: Array, frames: int) -> void:
	var path := store_path(curve)
	if path != -1:
		add_step(ECLParser.Steps.FOLLOW, maxi(frames, 1), path, 1)

# The number of a curve among the bullets' paths: the same one again if it's
# there, or the place of one that nothing follows anymore. -1 if there's no room
@warning_ignore("integer_division")
func store_path(curve: Array) -> int:
	var xs: PackedInt32Array = curve[0]
	var ys: PackedInt32Array = curve[1]
	var lengths: PackedInt32Array = curve[2]
	var last := xs.size() - 1
	var points := PackedInt32Array()
	for n in BulletState.PATH_STEPS + 1:
		var at := lengths[last] * n / BulletState.PATH_STEPS
		var k := clampi(lengths.bsearch(at) - 1, 0, last - 1)
		var piece := maxi(lengths[k + 1] - lengths[k], 1)
		points.append(xs[k] - xs[0] + (xs[k + 1] - xs[k]) * (at - lengths[k]) / piece)
		points.append(ys[k] - ys[0] + (ys[k + 1] - ys[k]) * (at - lengths[k]) / piece)
	var b := bullet_manager
	var size := BulletState.PATH_SIZE
	var count := b.paths.size() / size
	for path in count:
		if b.paths.slice(path * size, (path + 1) * size) == points:
			return path
	if count < BulletState.MAX_PATHS:
		b.paths.append_array(points)
		return count
	var used := {}
	for i in GameBoard.MAX_BULLETS:
		if b.is_used[i]:
			note_paths(b.steps, i * BulletState.MAX_STEPS * BulletState.STEP_SIZE, b.step_count[i], used)
	for t in t_active.size():
		if t_active[t]:
			note_paths(bullet_cfg, t * CFG + BulletState.CFG_STEPS, bullet_cfg[t * CFG + BulletState.CFG_STEP_COUNT], used)
	for path in count:
		if not used.has(path):
			for k in size:
				b.paths[path * size + k] = points[k]
			return path
	push_error("ECL: bullets follow too many different curves at once (max %d)" % BulletState.MAX_PATHS)
	return -1

# Notes the paths that a list of steps follows
func note_paths(steps: PackedInt32Array, from: int, count: int, used: Dictionary) -> void:
	for k in count:
		var step := from + k * BulletState.STEP_SIZE
		if steps[step] == ECLParser.Steps.FOLLOW:
			used[steps[step + 2]] = true

# Fires bullet n of amount, spaced evenly by length along a sampled curve.
# A closed curve (ends on its start) leaves no double bullet at the join
@warning_ignore("integer_division")
func fire_on_curve(enemy: int, curve: Array, n: int, amount: int, bullet_speed: int, direction: int, turn: int) -> void:
	var xs: PackedInt32Array = curve[0]
	var ys: PackedInt32Array = curve[1]
	var lengths: PackedInt32Array = curve[2]
	var steps := xs.size() - 1
	var total := lengths[steps]
	var closed := xs[0] == xs[steps] and ys[0] == ys[steps]
	var at := 0
	if amount == 1:
		at = total / 2
	elif closed:
		at = total * n / amount
	else:
		at = total * n / (amount - 1)
	# The piece holding that length, and the spot on it
	var k := clampi(lengths.bsearch(at) - 1, 0, steps - 1)
	var piece := lengths[k + 1] - lengths[k]
	var x := xs[k]
	var y := ys[k]
	if piece > 0:
		x += (xs[k + 1] - xs[k]) * (at - lengths[k]) / piece
		y += (ys[k + 1] - ys[k]) * (at - lengths[k]) / piece
	# The curve's direction there (the first piece that isn't a point)
	var tangent := 0
	for j in range(k, steps):
		if xs[j + 1] != xs[j] or ys[j + 1] != ys[j]:
			tangent = Math.iatan2(xs[j + 1] - xs[j], ys[j + 1] - ys[j])
			break
	var ox := origin_x(enemy)
	var oy := origin_y(enemy)
	x += ox
	y += oy
	var bullet_angle := turn
	match direction:
		ECLParser.CurveDirections.ACROSS:
			bullet_angle += tangent + GameBoard.QUARTER_TURN
		ECLParser.CurveDirections.ALONG:
			bullet_angle += tangent
		ECLParser.CurveDirections.OUTWARD, ECLParser.CurveDirections.EXPAND:
			if x != ox or y != oy:
				bullet_angle += Math.iatan2(x - ox, y - oy)
			else:
				bullet_angle += tangent + GameBoard.QUARTER_TURN
			if direction == ECLParser.CurveDirections.EXPAND:
				# The farthest point flies at SPEED, the others in proportion: the shape grows
				var far: int = curve[3]
				var d := Math.isqrt((x - ox) * (x - ox) + (y - oy) * (y - oy))
				bullet_speed = bullet_speed * d / far if far > 0 else 0
		ECLParser.CurveDirections.AT_PLAYER:
			bullet_angle += Math.iatan2(player.x_pos - x, player.y_pos - y)
	fire(enemy, Vector2i(x, y), bullet_angle, bullet_speed)

# ---------------------------------------------------------------------------
# Screen effects
# ---------------------------------------------------------------------------

# Changes an effect on a layer (SLE)
func set_layer_effect(layer: int, effect: int, value: int, frames: int) -> void:
	if layer < 0 or layer >= ECLParser.Layers.size() or effect < 0 or effect >= LAYER_DEFAULTS.size():
		push_error("ECL: SLE: unknown layer %d or effect %d" % [layer, effect])
		return
	var k := layer * LAYER_DEFAULTS.size() + effect
	if effect != ECLParser.LayerFx.FX_HUE:
		value = maxi(value, 0)
	layer_target[k] = value
	layer_frames[k] = maxi(frames, 0)
	if frames <= 0:
		layer_value[k] = value

# Notes something to draw this frame. values: its places and sizes, in units
func add_drawing(kind: Drawing, values: Array[int], color: int, opacity: int, on_top: bool, number := 0, text := "") -> void:
	if drawings.size() >= MAX_DRAWINGS:
		return
	var in_px := PackedFloat32Array()
	for v in values:
		in_px.append(v / float(GameBoard.UNIT))
	drawings.append({ "kind": kind, "values": in_px, "color": color, "opacity": opacity, "on_top": on_top, "number": number, "text": text })

# Changes a screen effect (SCR)
func set_screen(effect: int, value: int, frames: int) -> void:
	if effect < 0 or effect >= SCREEN_EFFECTS:
		push_error("ECL: SCR: unknown effect %d" % effect)
		return
	if effect == ECLParser.Screen.DARK:
		value = DARK_OFF if value <= 0 else value
	elif effect == ECLParser.Screen.FLIP_X or effect == ECLParser.Screen.FLIP_Y:
		value = FLIP_FULL if value != 0 else 0
	if effect == ECLParser.Screen.SHAKE:
		# Starts at full strength at once, then dies down over FRAMES (0: keeps shaking)
		screen_value[effect] = maxi(value, 0)
		screen_target[effect] = 0
		screen_frames[effect] = maxi(frames, 0)
	elif frames <= 0:
		screen_value[effect] = value
		screen_frames[effect] = 0
	else:
		screen_target[effect] = value
		screen_frames[effect] = frames

# ---------------------------------------------------------------------------
# Sound
# ---------------------------------------------------------------------------

# Plays a sound (once per frame)
func play_sound(sound: int) -> void:
	if sound < 0 or sound >= AssetList.sounds.size():
		push_error("ECL: SFX: unknown sound %d" % sound)
		return
	if not sound in sounds:
		sounds.append(sound)

# Changes the music (-1 = silence); the one before fades out over some frames
func play_music(track: int, fade: int) -> void:
	if track < -1 or track >= AssetList.music.size():
		push_error("ECL: MUS: unknown music %d" % track)
		return
	music = track
	music_fade = maxi(fade, 0)
	music_serial += 1
	music_time = 0
