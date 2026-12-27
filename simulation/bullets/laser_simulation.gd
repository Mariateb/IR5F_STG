extends LaserState
class_name LaserSimulation

# ---------------------------------------------------------------------------
# What lasers do every frame: aging, warning / beam / fade timing, movement,
# step lists, events and size / opacity tweens.
# With BulletCore, laser_step() in bullet_core.cpp runs this same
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
		if accel_frames[i] != 0:
			speed[i] += accel[i]
			if accel[i] < 0 and speed[i] <= 0:
				speed[i] = 0
				accel_frames[i] = 0
			elif accel_frames[i] > 0:
				accel_frames[i] -= 1
		if curve_frames[i] != 0:
			angle[i] = (angle[i] + curve[i]) & GameBoard.ANGLE_MASK
			if curve_frames[i] > 0:
				curve_frames[i] -= 1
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
			Kind.SHOT, Kind.FOLDED:
				fly_straight(i)
				var tail := end_point(i) if kind[i] == Kind.SHOT else point(i, point_count[i] - 1)
				if outside(x_pos[i], y_pos[i]) and outside(tail.x, tail.y) and travelled[i] > length[i]:
					is_used[i] = 0
			Kind.CURVE:
				angle[i] = (angle[i] + spin[i]) & GameBoard.ANGLE_MASK
				var v := Math.velocity(angle[i], speed[i])
				var from := Vector2i(x_pos[i], y_pos[i])
				gvx[i] += gx[i]
				gvy[i] += gy[i]
				x_pos[i] += v.x + gvx[i] / BulletManager.GRAVITY_SHIFT
				y_pos[i] += v.y + gvy[i] / BulletManager.GRAVITY_SHIFT
				if wall_count[i] > 0:
					if wall_mode[i] == BulletState.WallMode.BOUNCE:
						bounce(i, from)
					else:
						wrap_around(i)
				add_point(i)
				var tail := point(i, point_count[i] - 1)
				if outside(x_pos[i], y_pos[i]) and outside(tail.x, tail.y):
					is_used[i] = 0

# Moves a straight laser. Once it has bounced (FOLDED), its body follows its
# head around the corners
func fly_straight(i: int) -> void:
	var from := Vector2i(x_pos[i], y_pos[i])
	var tail := end_point(i)
	if kind[i] == Kind.FOLDED:
		var half := GameBoard.ANGLE_UNIT / 2
		if absi(((angle[i] - fold_angle[i] + half) & GameBoard.ANGLE_MASK) - half) >= FOLD_ANGLE:
			add_corner(i, x_pos[i], y_pos[i])
			fold_angle[i] = angle[i]
	var v := Math.velocity(angle[i], speed[i])
	x_pos[i] += v.x
	y_pos[i] += v.y
	travelled[i] += speed[i]
	if wall_count[i] > 0:
		var corner := bounce(i, from)
		if corner != NO_CORNER:
			if kind[i] == Kind.SHOT:
				kind[i] = Kind.FOLDED
				point_count[i] = 0
				add_corner(i, tail.x, tail.y)
				add_corner(i, corner.x, corner.y)
			else:
				move_head(i, corner.x, corner.y)
			add_corner(i, x_pos[i], y_pos[i])
			fold_angle[i] = angle[i]
	if kind[i] == Kind.FOLDED:
		move_head(i, x_pos[i], y_pos[i])
		cut_tail(i)

# Moves the first point of a FOLDED laser
func move_head(i: int, x: int, y: int) -> void:
	points_x[i * MAX_POINTS + point_head[i]] = x
	points_y[i * MAX_POINTS + point_head[i]] = y

# Keeps a FOLDED laser as long as it should be, measured along its body
@warning_ignore("integer_division")
func cut_tail(i: int) -> void:
	var left := mini(length[i], travelled[i])
	for k in point_count[i] - 1:
		var a := point(i, k)
		var b := point(i, k + 1)
		var by_x := b.x - a.x   # (not b - a: a Vector2i only holds 32 bits)
		var by_y := b.y - a.y
		var d := Math.isqrt(by_x * by_x + by_y * by_y)
		if d > 0 and d >= left:
			var index := i * MAX_POINTS + (point_head[i] - k - 1 + MAX_POINTS) % MAX_POINTS
			points_x[index] = a.x + by_x * left / d
			points_y[index] = a.y + by_y * left / d
			point_count[i] = k + 2
			return
		left -= d

const NO_CORNER := Vector2i(-0x40000000, 0)   # bounce(): it didn't

# Bounces a laser's head on the edges of the field when it goes out. Returns
# where it touched (for the corner), or NO_CORNER
@warning_ignore("integer_division")
func bounce(i: int, from: Vector2i) -> Vector2i:
	var w := walls[i]
	var by_x := x_pos[i] - from.x   # (not a Vector2i: it only holds 32 bits)
	var by_y := y_pos[i] - from.y
	var edge_x := -1
	var edge_y := -1
	if w & BulletState.WALL_LEFT and x_pos[i] < 0 and by_x < 0:
		edge_x = 0
	elif w & BulletState.WALL_RIGHT and x_pos[i] > GameBoard.FIELD_WIDTH and by_x > 0:
		edge_x = GameBoard.FIELD_WIDTH
	if w & BulletState.WALL_TOP and y_pos[i] < 0 and by_y < 0:
		edge_y = 0
	elif w & BulletState.WALL_BOTTOM and y_pos[i] > GameBoard.FIELD_HEIGHT and by_y > 0:
		edge_y = GameBoard.FIELD_HEIGHT
	if edge_x == -1 and edge_y == -1:
		return NO_CORNER
	var corner := Vector2i(edge_x, edge_y)
	if edge_y == -1:
		corner.y = from.y + by_y * (edge_x - from.x) / by_x
	elif edge_x == -1:
		corner.x = from.x + by_x * (edge_y - from.y) / by_y
	if edge_x != -1:
		x_pos[i] = 2 * edge_x - x_pos[i]
		angle[i] = (GameBoard.ANGLE_UNIT / 2 - angle[i]) & GameBoard.ANGLE_MASK
		gvx[i] = -gvx[i]
	if edge_y != -1:
		y_pos[i] = 2 * edge_y - y_pos[i]
		angle[i] = (-angle[i]) & GameBoard.ANGLE_MASK
		gvy[i] = -gvy[i]
	wall_count[i] -= 1
	queue_event_at(i, bounce_event[i], wall_count[i])
	return corner

# A curvy laser that left the field comes back on the other side
@warning_ignore("integer_division")
func wrap_around(i: int) -> void:
	var w := walls[i]
	var r := current_width(i) / 2
	var from := Vector2i(x_pos[i], y_pos[i])
	if w & BulletState.WALL_LEFT and x_pos[i] < -r:
		x_pos[i] += GameBoard.FIELD_WIDTH + 2 * r
	elif w & BulletState.WALL_RIGHT and x_pos[i] > GameBoard.FIELD_WIDTH + r:
		x_pos[i] -= GameBoard.FIELD_WIDTH + 2 * r
	if w & BulletState.WALL_TOP and y_pos[i] < -r:
		y_pos[i] += GameBoard.FIELD_HEIGHT + 2 * r
	elif w & BulletState.WALL_BOTTOM and y_pos[i] > GameBoard.FIELD_HEIGHT + r:
		y_pos[i] -= GameBoard.FIELD_HEIGHT + 2 * r
	if from != Vector2i(x_pos[i], y_pos[i]):
		wall_count[i] -= 1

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
				ECLNames.Steps.POP:
					queue_event(i, a)
					is_used[i] = 0
					return
				ECLNames.Steps.SPEED:
					speed[i] = maxi(a, 0)
				ECLNames.Steps.TURN:
					angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
				ECLNames.Steps.ANGLE:
					angle[i] = a & GameBoard.ANGLE_MASK
				ECLNames.Steps.AIM:
					angle[i] = aim_angle(i)
					if a > 0:
						speed[i] = a
				ECLNames.Steps.SIZE:
					tween_scale(i, a, frames)
				ECLNames.Steps.FADE:
					tween_alpha(i, a, frames)
				ECLNames.Steps.GHOST:
					ghost[i] = Ghosts.change(age[i], ghost[i], a != 0, frames)
		if frames > 0:
			match step_kind:
				ECLNames.Steps.ACCEL:
					speed[i] = maxi(speed[i] + a, 0)
				ECLNames.Steps.CURVE:
					angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
				ECLNames.Steps.HOME:
					var diff := ((aim_angle(i) - angle[i] + GameBoard.ANGLE_UNIT / 2) & GameBoard.ANGLE_MASK) - GameBoard.ANGLE_UNIT / 2
					angle[i] = (angle[i] + clampi(diff, -a, a)) & GameBoard.ANGLE_MASK
		if step_kind == ECLNames.Steps.EMIT:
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
	queue_event_at(i, event_address[i], param)

# Queues a laser event at a label (address + 1, 0 = none)
func queue_event_at(i: int, address: int, param: int) -> void:
	if address == 0 or owner[i] == -1:
		return
	var laser_length := length[i]
	if kind[i] == Kind.SHOT or kind[i] == Kind.FOLDED:
		laser_length = mini(length[i], travelled[i])
	elif kind[i] == Kind.CURVE:
		laser_length = (point_count[i] - 1) * speed[i]
	events.append_array([owner[i], owner_gen[i], address - 1, x_pos[i], y_pos[i], angle[i], speed[i], param, color[i], -1, 0, laser_length])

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
