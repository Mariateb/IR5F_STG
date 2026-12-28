extends EclActions
class_name EnemyManager

# ---------------------------------------------------------------------------
# The enemies and their scripts, as the rest of the game sees it:
#   spawn(), set_ecl_script(), start_stage()   start enemies
#   step()                                      one frame: scripts, movement, death
#   damage(), enemy_at()                        the player's shots
#   spell_*, screen_value                       for the HUD and the renderer
#   sounds, sound_settings                      to play after each step (SoundPlayer)
# Built in layers: see EnemyState.
# ---------------------------------------------------------------------------

# Makes the enemy pool and links it to the bullets, lasers and player
func _init(p_bullets: BulletManager, p_player: PlayerState, p_seed: int = 1, p_lasers: LaserManager = null) -> void:
	bullet_manager = p_bullets
	# Weak references to avoid a reference cycle
	bullet_manager.enemies_ref = weakref(self)
	lasers = p_lasers if p_lasers != null else LaserManager.new()
	lasers.enemies_ref = weakref(self)
	lasers.player = p_player
	player = p_player
	bullet_manager.lasers = lasers
	expr_stack.resize(64)
	for e in SCREEN_EFFECTS:
		screen_value.append(0)
		screen_target.append(0)
		screen_frames.append(0)
	screen_value[ECLNames.Screen.DARK] = DARK_OFF
	for layer in ECLNames.Layers.size():
		layer_value.append_array(PackedInt32Array(LAYER_DEFAULTS))
	layer_target = layer_value.duplicate()
	layer_frames.resize(layer_value.size())
	rng_state = p_seed & 0xFFFFFFFF
	if rng_state == 0:
		rng_state = 1

	var n := GameBoard.MAX_ENEMIES
	is_used.resize(n)
	x_pos.resize(MOVERS)
	y_pos.resize(MOVERS)
	hp.resize(n)
	is_boss.resize(n)
	age.resize(n)
	radius.resize(MOVERS)
	hp_max.resize(n)
	mortal.resize(n)
	dying.resize(n)
	death_label.resize(n)
	player_label.resize(n * PLAYER_EVENTS)
	player_label.fill(-1)
	player_task.resize(n * PLAYER_EVENTS)
	message_wanted.resize(n * MAX_MESSAGES)
	message_label.resize(n * MAX_MESSAGES)
	message_label.fill(-1)
	kinds.resize(n)
	class_number.resize(n)
	role.resize(n)
	touch_label.resize(n)
	touch_label.fill(-1)
	is_touched.resize(n)
	draw_label.resize(n)
	draw_label.fill(-1)
	shot_label.resize(n)
	shot_label.fill(-1)
	shot_damage.resize(n)
	wall_width.resize(n)
	wall_height.resize(n)
	is_anchored.resize(n)
	threshold_hp.resize(n * MAX_THRESHOLDS)
	threshold_label.resize(n * MAX_THRESHOLDS)
	threshold_label.fill(-1)
	threshold_quiet.resize(n * MAX_THRESHOLDS)
	bar_cards.resize(n)
	health_bar.resize(n)
	bar_style.resize(n)
	card_slot.resize(n)
	in_team.resize(n)
	is_sharing.resize(n)
	is_waiting.resize(n)
	team_state.resize(MAX_CARDS)
	spell_active.resize(MAX_CARDS)
	spell_name.resize(MAX_CARDS)
	spell_type.resize(MAX_CARDS)
	spell_frames.resize(MAX_CARDS)
	spell_timer.resize(MAX_CARDS)
	spell_delay.resize(MAX_CARDS)
	spell_timed_out.resize(MAX_CARDS)
	spell_goal.resize(MAX_CARDS)
	goal_reached.resize(MAX_CARDS)
	is_bonus_lost.resize(MAX_CARDS)
	is_card_cut.resize(MAX_CARDS)
	spell_serial.resize(MAX_CARDS)
	boss_name.resize(MAX_CARDS)
	boss_bars.resize(MAX_CARDS)
	sprite.resize(n)
	portrait.resize(n)
	portrait.fill(-1)
	is_stage.resize(n)
	entered.resize(n)
	drop_power.resize(n)
	drop_points.resize(n)
	drop_pieces.resize(n)

	parent.resize(MOVERS)
	parent.fill(-1)
	parent_gen.resize(MOVERS)
	generation.resize(MOVERS)

	move_mode.resize(MOVERS)
	dx.resize(MOVERS)
	dy.resize(MOVERS)
	angle.resize(MOVERS)
	speed.resize(MOVERS)
	turn.resize(MOVERS)
	accel.resize(MOVERS)
	turn_frames.resize(MOVERS)
	accel_frames.resize(MOVERS)
	top_speed.resize(MOVERS)
	home_turn.resize(MOVERS)
	home_frames.resize(MOVERS)
	gravity_x.resize(MOVERS)
	gravity_y.resize(MOVERS)
	has_gravity.resize(MOVERS)
	fall_x.resize(MOVERS)
	fall_y.resize(MOVERS)
	edge_mode.resize(MOVERS)
	edge_sides.resize(MOVERS)
	edge_count.resize(MOVERS)
	hits_walls.resize(MOVERS)
	bounce_label.resize(MOVERS)
	own_accel.resize(MOVERS)
	own_accel_frames.resize(MOVERS)
	own_turn.resize(MOVERS)
	own_turn_frames.resize(MOVERS)
	move_start_x.resize(MOVERS)
	move_start_y.resize(MOVERS)
	move_target_x.resize(MOVERS)
	move_target_y.resize(MOVERS)
	move_total_frames.resize(MOVERS)
	move_elapsed_frames.resize(MOVERS)
	move_easing.resize(MOVERS)
	move_c1x.resize(MOVERS)
	move_c1y.resize(MOVERS)
	move_c2x.resize(MOVERS)
	move_c2y.resize(MOVERS)
	move_shape.resize(MOVERS * CURVE_SIZE)
	orbit_cx.resize(MOVERS)
	orbit_cy.resize(MOVERS)
	orbit_radius.resize(MOVERS)
	orbit_radius_speed.resize(MOVERS)
	orbit_angle.resize(MOVERS)
	orbit_speed.resize(MOVERS)
	bound_x1.resize(MOVERS)
	bound_y1.resize(MOVERS)
	bound_x2.resize(MOVERS)
	bound_y2.resize(MOVERS)

	scripts.resize(n)
	scripts.fill(-1)
	variables.resize(n * SHARED_VARS)

	var threads := n * MAX_THREADS + 1   # and CURVE_THREAD
	t_active.resize(threads)
	t_pointer.resize(threads)
	t_counter.resize(threads)
	t_call_depth.resize(threads)
	t_call_stack.resize(threads * CALL_DEPTH)
	t_call_locals.resize(threads * CALL_DEPTH * LOCAL_VARS)
	t_call_kept.resize(threads * CALL_DEPTH)
	t_call_loop.resize(threads * CALL_DEPTH)
	t_loop_depth.resize(threads)
	t_loop_base.resize(threads)
	t_loop_start.resize(threads * LOOP_DEPTH)
	t_loop_left.resize(threads * LOOP_DEPTH)
	t_has_origin.resize(threads)
	t_from.resize(threads)
	t_from_x.resize(threads)
	t_from_y.resize(threads)
	t_origin_x.resize(threads)
	t_origin_y.resize(threads)
	t_src_bullet.resize(threads)
	t_src_gen.resize(threads)
	t_other.resize(threads)
	t_other.fill(-1)
	t_other_gen.resize(threads)
	t_vars.resize(threads * LOCAL_VARS)
	t_serial.resize(threads)
	t_mirror.resize(threads)
	t_result.resize(threads)
	t_result2.resize(threads)
	t_curve.resize(threads * CURVE_SIZE)
	t_is_shape.resize(threads)
	t_curve_next.resize(threads)
	bullet_cfg.resize(n * MAX_THREADS * CFG)

# ---------------------------------------------------------------------------
# Update
# ---------------------------------------------------------------------------

# A new frame: nothing of the last one is left to play or to show. The music
# goes on, even in slow motion
func start_frame() -> void:
	sounds.clear()
	sound_settings.clear()
	bullet_manager.fired_from.clear()
	music_time += 1
	kills.clear()
	prints.clear()

@warning_ignore("integer_division")
# Simulates one frame of the enemies
func step() -> void:
	start_frame()
	for e in SCREEN_EFFECTS:
		if screen_frames[e] > 0:
			screen_value[e] += (screen_target[e] - screen_value[e]) / screen_frames[e]
			screen_frames[e] -= 1
	if layer_frames.count(0) < layer_frames.size():
		for k in layer_frames.size():
			if layer_frames[k] > 0:
				layer_value[k] += (layer_target[k] - layer_value[k]) / layer_frames[k]
				layer_frames[k] -= 1
	if title_time > 0:
		title_age += 1
		if title_age >= title_time + 2 * TITLE_FADE:
			title_time = 0
	if not dialogue.stops_game():
		for card in MAX_CARDS:
			if spell_delay[card] > 0:
				spell_delay[card] -= 1
			elif spell_timer[card] > 0:   # a spell card's timer, or a non-spell's (TMR)
				spell_timer[card] -= 1
				if spell_timer[card] == 0:
					spell_timed_out[card] = 1

	# Whoever stopped time is gone, or its thread ended: time goes on
	if is_time_stopped() and (is_used[time_enemy] == 0 or t_active[time_thread] == 0):
		resume_time()
	stop_player_effects()
	if player_events != 0 and not is_time_stopped():   # it waits for time to go on
		run_player_code()
	if not is_time_stopped():   # messages too
		run_message_code()
		run_touch_code()

	# What the enemies fire from here waits, then goes at once (what's in this
	# loop doesn't look at the bullets, except the scripts' instructions)
	bullet_manager.open_waiting()
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # next enemy (skips free slots natively)
		if i == -1:
			break
		if is_time_stopped() and i != time_enemy:
			continue
		step_scripts(i)
		if is_used[i] == 0:
			continue

		update_movement(i)
		if hits_walls[i] == 1 and move_mode[i] == Move.VELOCITY and terrain.has_solid(self):
			terrain.stop_entity(self, i)
		age[i] += 1

		if is_sharing[i]:
			hp[i] = shared_hp()

		# Death: its HP ran out (damage() during the last frame), or its death code ended
		if mortal[i] and dying[i] == 0 and hp[i] <= 0:
			kill(i)
		elif mortal[i] and dying[i] == 0 and threshold_label[i * MAX_THRESHOLDS] >= 0 and hp[i] <= threshold_hp[i * MAX_THRESHOLDS]:
			cross_threshold(i, reached_threshold(i))
		elif not alarm_time.is_empty() and dying[i] == 0 and due_alarm(i) != -1:
			run_alarm(i, due_alarm(i))
		elif dying[i] and not has_threads(i):
			delete_enemy(i)
		if is_used[i] == 0:
			continue

		# Leaving the field: only once it has been inside (enemies usually
		# appear off-screen), or after 10 seconds without ever coming in. What's
		# in the level the player walks through waits there
		if is_boss[i] or is_stage[i] or enemy_number(i) == team_host:
			continue
		var inside := x_pos[i] >= 0 and x_pos[i] <= GameBoard.FIELD_WIDTH and y_pos[i] >= 0 and y_pos[i] <= GameBoard.FIELD_HEIGHT
		if inside:
			entered[i] = 1
		# Despawns only after entering the field (or after 10 s)
		elif entered[i] or age[i] > 600:
			if is_far(i) and not (is_anchored[i] == 1 and terrain.keeps(x_pos[i], y_pos[i], radius[i] + GameBoard.DESPAWN_MARGIN)):
				is_used[i] = 0   # its slaves stay (like a rocket leaving its sparks behind)

	run_events()
	bullet_manager.close_waiting()
	step_team()
	wall_count = 0
	i = wall_width.size() - wall_width.count(0)
	if i > 0:
		for e in GameBoard.MAX_ENEMIES:
			wall_count += int(is_used[e] == 1 and wall_width[e] > 0)

# Test for an enemy well off the field
func is_far(enemy: int) -> bool:
	var r := radius[enemy] + GameBoard.DESPAWN_MARGIN
	return x_pos[enemy] < -r or x_pos[enemy] > GameBoard.FIELD_WIDTH + r or y_pos[enemy] < -r or y_pos[enemy] > GameBoard.FIELD_HEIGHT + r

# Stops the effects on the player whose enemy is gone
func stop_player_effects() -> void:
	if player == null:
		return
	var effect := player.effect_on.find(1)
	while effect != -1:
		var enemy := player.effect_owner[effect]
		if is_used[enemy] == 0 or generation[enemy] != player.effect_owner_gen[effect]:
			player.stop_effect(effect)
		effect = player.effect_on.find(1, effect + 1)

# on_draw: at the end of the frame, when everything is in its place. Each one
# runs to its end at once
func run_drawings() -> void:
	drawings.clear()
	if draw_label.count(-1) == draw_label.size():
		return
	var saved := cur
	for e in GameBoard.MAX_ENEMIES:
		if is_used[e] == 0 or draw_label[e] < 0:
			continue
		var thread := start_thread(e, draw_label[e])
		if thread == -1:
			continue
		cur = thread
		ScriptReport.vm = self
		run_thread(e)
		ScriptReport.vm = null
		t_active[thread] = 0
	cur = saved

# Runs the events queued by bullets (EMIT / POP steps, XPOP). Each one starts a
# thread of the bullet's owner at the event label, acting from the bullet's
# position, with $32 = the bullet's angle, $33 = its speed, $34 = the step's value
# $35 = its color and $36 = its length (lasers). $37-$40 = the values it carries (BVL).
# The thread runs right away; most events end in the same frame (TEN or end of
# code), which frees the thread for the next event.
@warning_ignore("integer_division")
# Runs the bullet and laser events
func run_events() -> void:
	if bullet_manager.events.is_empty() and lasers.events.is_empty():
		return
	var queue := bullet_manager.events
	queue.append_array(lasers.events)
	bullet_manager.events = PackedInt32Array()
	var carried := bullet_manager.event_values   # the bullets' only: they come first
	bullet_manager.event_values = PackedInt32Array()
	lasers.events = PackedInt32Array()
	var count := queue.size() / BulletManager.EVENT_SIZE
	var trail_thread := -1    # the thread that just set up a trail's bullet...
	var trail_address := -1   # ...with this code
	for e in count:
		var base := e * BulletManager.EVENT_SIZE
		var enemy := queue[base + BulletManager.EV_OWNER]
		if is_used[enemy] == 0 or generation[enemy] != queue[base + BulletManager.EV_GEN] or scripts[enemy] == -1:
			continue
		# A trail: the bullets left together share one setup
		var is_trail := queue[base + BulletManager.EV_LENGTH] == BulletManager.TRAIL_EVENT
		if is_trail and queue[base + BulletManager.EV_PARAM] == 0 and trail_address == queue[base + BulletManager.EV_ADDRESS] \
				and trail_thread / MAX_THREADS == enemy:
			fire_trail(enemy, trail_thread, queue, base)
			continue
		trail_address = -1
		var thread := start_thread(enemy, queue[base + BulletManager.EV_ADDRESS])
		if thread == -1:
			continue
		t_has_origin[thread] = 1
		t_origin_x[thread] = queue[base + BulletManager.EV_X]
		t_origin_y[thread] = queue[base + BulletManager.EV_Y]
		t_src_bullet[thread] = queue[base + BulletManager.EV_BULLET]
		t_src_gen[thread] = queue[base + BulletManager.EV_BULLET_GEN]
		t_vars[thread * LOCAL_VARS + 0] = queue[base + BulletManager.EV_ANGLE]
		t_vars[thread * LOCAL_VARS + 1] = queue[base + BulletManager.EV_SPEED]
		t_vars[thread * LOCAL_VARS + 2] = queue[base + BulletManager.EV_PARAM]
		t_vars[thread * LOCAL_VARS + 3] = queue[base + BulletManager.EV_COLOR]
		t_vars[thread * LOCAL_VARS + 4] = queue[base + BulletManager.EV_LENGTH]
		t_other[thread] = -1
		if queue[base + BulletManager.EV_LENGTH] <= BulletManager.TOUCH_EVENT:
			t_other[thread] = BulletManager.TOUCH_EVENT - queue[base + BulletManager.EV_LENGTH]
			t_other_gen[thread] = queue[base + BulletManager.EV_PARAM]
			t_vars[thread * LOCAL_VARS + 2] = 0
			t_vars[thread * LOCAL_VARS + 4] = 0
		# The values it carries, if this script uses them. An event just before
		# may have changed them (BVS)
		if (e + 1) * BulletManager.VALUE_COUNT <= carried.size() and ECLScripts.script_locals[scripts[enemy]] > EVENT_VARS:
			var source := source_bullet(thread)
			for k in BulletManager.VALUE_COUNT:
				t_vars[thread * LOCAL_VARS + EVENT_VARS + k] = carried[e * BulletManager.VALUE_COUNT + k] if source == -1 \
						else bullet_manager.values[source * BulletManager.VALUE_COUNT + k]
		cur = thread
		ScriptReport.vm = self
		run_thread(enemy)
		ScriptReport.vm = null
		if is_trail:
			t_active[thread] = 0
			fire_trail(enemy, thread, queue, base)
			trail_thread = thread
			trail_address = queue[base + BulletManager.EV_ADDRESS]

# Fires the bullet of a trail (BTR), with the setup its thread just made
func fire_trail(enemy: int, thread: int, queue: PackedInt32Array, base: int) -> void:
	cur = thread
	t_src_bullet[thread] = queue[base + BulletManager.EV_BULLET]
	t_src_gen[thread] = queue[base + BulletManager.EV_BULLET_GEN]
	fire(enemy, Vector2i(queue[base + BulletManager.EV_X], queue[base + BulletManager.EV_Y]),
			queue[base + BulletManager.EV_ANGLE], queue[base + BulletManager.EV_SPEED])
