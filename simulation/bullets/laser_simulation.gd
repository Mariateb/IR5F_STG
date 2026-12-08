extends LaserState
class_name LaserSimulation

# ---------------------------------------------------------------------------
# What lasers do every frame: aging, warning / beam / fade timing, movement,
# step lists, events and size / opacity tweens.
# With BulletCore (version 4), laser_step() in bullet_core.cpp runs this same
# logic, bit for bit; the GDScript below is the fallback and the reference the
# `core` test compares it with.
# ---------------------------------------------------------------------------

# Simulates one frame of the lasers, in C++ or GDScript
func step() -> void:
	var enemies: EnemyManager = enemies_ref.get_ref() if enemies_ref != null else null
	follow_orders()
	if core_lasers():
		# No laser alive: nothing to do, and the call into C++ costs more
		# (it takes out and puts back every laser array) than this check
		if is_used.find(1) == -1:
			return
		ClassDB.class_call_static(&"BulletCore", &"laser_step", self, enemies, player, Math.sin_table, Math.atan_table, BulletManager.CORE_CONSTANTS)
		return
	simulate(enemies)

# Goes on with the orders given to one laser (turn, move). Not in C++: few
# lasers have one, so both versions share this
@warning_ignore("integer_division")
func follow_orders() -> void:
	var i := is_ordered.find(1)
	while i != -1:
		if is_used[i] == 0:
			is_ordered[i] = 0
		elif freeze[i] == 0:
			if turn_frames[i] > 0:
				var by := turn_left[i] / turn_frames[i]
				angle[i] = (angle[i] + by) & GameBoard.ANGLE_MASK
				turn_left[i] -= by
				turn_frames[i] -= 1
			if move_frames[i] > 0:
				x_pos[i] += (move_x[i] - x_pos[i]) / move_frames[i]
				y_pos[i] += (move_y[i] - y_pos[i]) / move_frames[i]
				move_frames[i] -= 1
			is_ordered[i] = int(turn_frames[i] > 0 or move_frames[i] > 0)
		i = is_ordered.find(1, i + 1)

@warning_ignore("integer_division")
# (GDSCRIPT TWIN) Simulates one frame of the lasers
func simulate(enemies: EnemyManager) -> void:
	for i in MAX_LASERS:
		if is_used[i] == 0:
			continue
		if freeze[i] > 0:
			freeze[i] -= 1
			continue
		age[i] += 1
		if scale_frames[i] > 0:
			scale[i] += (scale_target[i] - scale[i]) / scale_frames[i]
			scale_frames[i] -= 1
		if alpha_frames[i] > 0:
			alpha[i] += (alpha_target[i] - alpha[i]) / alpha_frames[i]
			alpha_frames[i] -= 1
		if step_index[i] < step_count[i]:
			run_steps(i)
			if is_used[i] == 0:   # popped
				continue
		match kind[i]:
			Kind.FIXED:
				if attached[i] and owner[i] != -1 and enemies != null:
					var o := owner[i]
					if enemies.is_used[o] and enemies.generation[o] == owner_gen[i]:
						x_pos[i] = enemies.x_pos[o]
						y_pos[i] = enemies.y_pos[o]
				angle[i] = (angle[i] + spin[i]) & GameBoard.ANGLE_MASK
				if age[i] >= warn[i] + active[i] + fade_frames[i]:
					is_used[i] = 0
			Kind.SHOT:
				var v := Math.velocity(angle[i], speed[i])
				x_pos[i] += v.x
				y_pos[i] += v.y
				travelled[i] += speed[i]
				var tail := end_point(i)
				if outside(x_pos[i], y_pos[i]) and outside(tail.x, tail.y) and travelled[i] > length[i]:
					is_used[i] = 0
			Kind.CURVE:
				angle[i] = (angle[i] + spin[i]) & GameBoard.ANGLE_MASK
				var v := Math.velocity(angle[i], speed[i])
				x_pos[i] += v.x
				y_pos[i] += v.y
				add_point(i)
				var tail := point(i, point_count[i] - 1)
				if outside(x_pos[i], y_pos[i]) and outside(tail.x, tail.y):
					is_used[i] = 0

# Runs the laser's current step, like BulletManager.run_steps (same timing rules)
@warning_ignore("integer_division")
# Runs the laser's steps (BSQ)
func run_steps(i: int) -> void:
	var size := BulletManager.MAX_STEPS * BulletManager.STEP_SIZE
	while step_index[i] < step_count[i]:
		var base := i * size + step_index[i] * BulletManager.STEP_SIZE
		var step_kind := steps[base]
		var frames := steps[base + 1]
		var a := steps[base + 2]
		var b := steps[base + 3]
		if step_timer[i] == 0:
			match step_kind:
				ECLParser.Steps.POP:
					queue_event(i, a)
					is_used[i] = 0
					return
				ECLParser.Steps.SPEED:
					speed[i] = maxi(a, 0)
				ECLParser.Steps.TURN:
					angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
				ECLParser.Steps.ANGLE:
					angle[i] = a & GameBoard.ANGLE_MASK
				ECLParser.Steps.AIM:
					angle[i] = aim_angle(i)
					if a > 0:
						speed[i] = a
				ECLParser.Steps.SIZE:
					tween_scale(i, a, frames)
				ECLParser.Steps.FADE:
					tween_alpha(i, a, frames)
		if frames > 0:
			match step_kind:
				ECLParser.Steps.ACCEL:
					speed[i] = maxi(speed[i] + a, 0)
				ECLParser.Steps.CURVE:
					angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
				ECLParser.Steps.HOME:
					var diff := ((aim_angle(i) - angle[i] + GameBoard.ANGLE_UNIT / 2) & GameBoard.ANGLE_MASK) - GameBoard.ANGLE_UNIT / 2
					angle[i] = (angle[i] + clampi(diff, -a, a)) & GameBoard.ANGLE_MASK
		if step_kind == ECLParser.Steps.EMIT:
			if step_timer[i] == 0 or (a > 0 and step_timer[i] % a == 0):
				queue_event(i, b)
		step_timer[i] += 1
		if step_timer[i] < frames:
			break
		step_index[i] += 1
		step_timer[i] = 0
		if frames > 0:
			break

# Queues a laser event
func queue_event(i: int, param: int) -> void:
	if event_address[i] == 0 or owner[i] == -1:
		return
	var laser_length := length[i]
	if kind[i] == Kind.SHOT:
		laser_length = mini(length[i], travelled[i])
	elif kind[i] == Kind.CURVE:
		laser_length = (point_count[i] - 1) * speed[i]
	events.append_array([owner[i], owner_gen[i], event_address[i] - 1, x_pos[i], y_pos[i], angle[i], speed[i], param, color[i], -1, 0, laser_length])

# Changes the width over some frames
# (one function each: packed arrays are copied when passed to a function)
func tween_scale(i: int, target: int, frames: int) -> void:
	target = maxi(target, 0)
	if frames <= 0:
		scale[i] = target
		scale_frames[i] = 0
	else:
		scale_target[i] = target
		scale_frames[i] = frames

# Changes the opacity over some frames
func tween_alpha(i: int, target: int, frames: int) -> void:
	target = clampi(target, 0, BulletManager.OPAQUE)
	if frames <= 0:
		alpha[i] = target
		alpha_frames[i] = 0
	else:
		alpha_target[i] = target
		alpha_frames[i] = frames
