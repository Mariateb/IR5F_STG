extends LaserSimulation
class_name LaserManager

# ---------------------------------------------------------------------------
# The lasers, as the rest of the game sees it:
#   spawn_fixed(), spawn_shot(), spawn_curve()   LFX, LSH, LCV
#   step()                                       one frame (LaserSimulation)
#   hits(), nearest_point()                      collisions
#   group_*()                                    X instructions
#   turn_laser(), move_laser(), end_laser()...   orders to one laser (LTU, LMV, LEN...)
# What a laser is: laser_state.gd.
# ---------------------------------------------------------------------------

# Makes the laser pool
func _init() -> void:
	var n := MAX_LASERS
	is_used.resize(n)
	generation.resize(n)
	is_ordered.resize(n)
	turn_left.resize(n)
	turn_frames.resize(n)
	move_x.resize(n)
	move_y.resize(n)
	move_frames.resize(n)
	kind.resize(n)
	owner.resize(n)
	owner_gen.resize(n)
	attached.resize(n)
	event_address.resize(n)
	x_pos.resize(n)
	y_pos.resize(n)
	angle.resize(n)
	speed.resize(n)
	spin.resize(n)
	length.resize(n)
	width.resize(n)
	warn.resize(n)
	active.resize(n)
	grow_frames.resize(n)
	fade_frames.resize(n)
	age.resize(n)
	travelled.resize(n)
	color.resize(n)
	group.resize(n)
	freeze.resize(n)
	scale.resize(n)
	scale_target.resize(n)
	scale_frames.resize(n)
	alpha.resize(n)
	alpha_target.resize(n)
	alpha_frames.resize(n)
	ghost.resize(n)
	step_count.resize(n)
	step_index.resize(n)
	step_timer.resize(n)
	steps.resize(n * BulletManager.MAX_STEPS * BulletManager.STEP_SIZE)
	points_x.resize(n * MAX_POINTS)
	points_y.resize(n * MAX_POINTS)
	point_count.resize(n)
	point_head.resize(n)
	accel.resize(n)
	accel_frames.resize(n)
	curve.resize(n)
	curve_frames.resize(n)
	gx.resize(n)
	gy.resize(n)
	gvx.resize(n)
	gvy.resize(n)
	wall_mode.resize(n)
	walls.resize(n)
	wall_count.resize(n)
	bounce_event.resize(n)
	fold_angle.resize(n)

# ---------------------------------------------------------------------------
# Spawning
# ---------------------------------------------------------------------------

# Fires a laser of any kind with a bullet setup
@warning_ignore("integer_division")
func new_laser(p_kind: int, pos: Vector2i, p_angle: int, p_width: int, cfg: PackedInt32Array, row: int, p_owner: int, p_owner_gen: int) -> int:
	var slot := is_used.find(0)
	if slot == -1:
		return -1
	if cfg.is_empty():
		cfg = BulletManager.DEFAULT_CFG
		row = 0
	pos = pos.clamp(-GameBoard.FARTHEST, GameBoard.FARTHEST)
	is_used[slot] = 1
	generation[slot] += 1
	is_ordered[slot] = 0
	turn_left[slot] = 0
	turn_frames[slot] = 0
	move_x[slot] = 0
	move_y[slot] = 0
	move_frames[slot] = 0
	kind[slot] = p_kind
	owner[slot] = p_owner
	owner_gen[slot] = p_owner_gen
	attached[slot] = 0
	event_address[slot] = cfg[row + BulletManager.CFG_EVENT]
	x_pos[slot] = pos.x
	y_pos[slot] = pos.y
	angle[slot] = p_angle & GameBoard.ANGLE_MASK
	speed[slot] = 0
	spin[slot] = 0
	width[slot] = p_width if p_width > 0 else DEFAULT_WIDTH
	warn[slot] = 0
	active[slot] = 0
	age[slot] = 0
	travelled[slot] = 0
	color[slot] = cfg[row + BulletManager.CFG_COLOR]
	group[slot] = cfg[row + BulletManager.CFG_GROUP]
	freeze[slot] = 0
	scale[slot] = cfg[row + BulletManager.CFG_SCALE]
	scale_target[slot] = cfg[row + BulletManager.CFG_SCALE_TARGET]
	scale_frames[slot] = cfg[row + BulletManager.CFG_SCALE_FRAMES]
	alpha[slot] = cfg[row + BulletManager.CFG_ALPHA]
	alpha_target[slot] = cfg[row + BulletManager.CFG_ALPHA_TARGET]
	alpha_frames[slot] = cfg[row + BulletManager.CFG_ALPHA_FRAMES]
	ghost[slot] = Ghosts.GHOST if cfg[row + BulletManager.CFG_SPAWN] >= Ghosts.GHOST else 0
	var flies := p_kind != Kind.FIXED
	accel[slot] = cfg[row + BulletManager.CFG_ACCEL] if flies else 0
	accel_frames[slot] = cfg[row + BulletManager.CFG_ACCEL_FRAMES] if flies else 0
	curve[slot] = cfg[row + BulletManager.CFG_TURN] if flies else 0
	curve_frames[slot] = cfg[row + BulletManager.CFG_TURN_FRAMES] if flies else 0
	var g := cfg[row + BulletManager.CFG_GRAVITY] if p_kind == Kind.CURVE else 0
	var ga := cfg[row + BulletManager.CFG_GRAVITY_ANGLE]
	gx[slot] = Math.icos(ga) * g / BulletManager.GRAVITY_SHIFT
	gy[slot] = Math.isin(ga) * g / BulletManager.GRAVITY_SHIFT
	gvx[slot] = 0
	gvy[slot] = 0
	wall_mode[slot] = cfg[row + BulletManager.CFG_WALL_MODE]
	if wall_mode[slot] == BulletState.WallMode.BOUNCE_EDGE:   # a laser bounces with its tip
		wall_mode[slot] = BulletState.WallMode.BOUNCE
	if not flies or (p_kind == Kind.SHOT and wall_mode[slot] == BulletState.WallMode.WRAP):
		wall_mode[slot] = BulletState.WallMode.NONE
	walls[slot] = cfg[row + BulletManager.CFG_WALLS]
	wall_count[slot] = cfg[row + BulletManager.CFG_WALL_COUNT] if wall_mode[slot] != BulletState.WallMode.NONE else 0
	bounce_event[slot] = cfg[row + BulletManager.CFG_BOUNCE_EVENT]
	fold_angle[slot] = 0
	point_count[slot] = 0
	point_head[slot] = 0
	var count := clampi(cfg[row + BulletManager.CFG_STEP_COUNT], 0, BulletManager.MAX_STEPS)
	step_count[slot] = count
	step_index[slot] = 0
	step_timer[slot] = 0
	var size := BulletManager.MAX_STEPS * BulletManager.STEP_SIZE
	for k in count * BulletManager.STEP_SIZE:
		steps[slot * size + k] = cfg[row + BulletManager.CFG_STEPS + k]
	return slot

# Fires a beam (LFX)
func spawn_fixed(pos: Vector2i, p_angle: int, p_length: int, p_width: int, p_warn: int, p_active: int, p_spin: int, cfg: PackedInt32Array, row: int, p_owner: int = -1, p_owner_gen: int = 0, p_attached: bool = false, p_grow: int = GROW_FRAMES, p_fade: int = FADE_FRAMES) -> int:
	var slot := new_laser(Kind.FIXED, pos, p_angle, p_width, cfg, row, p_owner, p_owner_gen)
	if slot != -1:
		length[slot] = clampi(p_length, -GameBoard.LONGEST_LASER, GameBoard.LONGEST_LASER)
		warn[slot] = maxi(p_warn, 0)
		active[slot] = maxi(p_active, 1)
		spin[slot] = p_spin
		attached[slot] = int(p_attached)
		grow_frames[slot] = maxi(p_grow, 0)
		fade_frames[slot] = maxi(p_fade, 0)
	return slot

# Fires a straight moving laser (LSH)
func spawn_shot(pos: Vector2i, p_angle: int, p_speed: int, p_length: int, p_width: int, cfg: PackedInt32Array, row: int, p_owner: int = -1, p_owner_gen: int = 0) -> int:
	var slot := new_laser(Kind.SHOT, pos, p_angle, p_width, cfg, row, p_owner, p_owner_gen)
	if slot != -1:
		speed[slot] = p_speed
		length[slot] = clampi(p_length, -GameBoard.LONGEST_LASER, GameBoard.LONGEST_LASER)
	return slot

# Fires a curvy laser (LCV)
func spawn_curve(pos: Vector2i, p_angle: int, p_speed: int, p_points: int, p_turn: int, p_width: int, cfg: PackedInt32Array, row: int, p_owner: int = -1, p_owner_gen: int = 0) -> int:
	var slot := new_laser(Kind.CURVE, pos, p_angle, p_width, cfg, row, p_owner, p_owner_gen)
	if slot != -1:
		speed[slot] = p_speed
		length[slot] = clampi(p_points, 2, MAX_POINTS)
		spin[slot] = p_turn
		add_point(slot)
	return slot

# ---------------------------------------------------------------------------
# Collision: does a circle (px, py, r) touch any harmful laser?
# Integer math only, so it gives the same answer on every machine.
# ---------------------------------------------------------------------------

# Test for a circle touching a laser
func hits(px: int, py: int, r: int) -> bool:
	for i in MAX_LASERS:
		if is_used[i] == 0 or not is_harmful(i):
			continue
		var reach := r + current_width(i) / 2
		if has_points(i):
			for k in point_count[i] - 1:
				if not is_gap(i, k) and segment_hit(point(i, k), point(i, k + 1), px, py, reach):
					return true
		elif segment_hit(Vector2i(x_pos[i], y_pos[i]), end_point(i), px, py, reach):
			return true
	return false

# Closest point of a laser
func nearest_point(i: int, px: int, py: int) -> Vector2i:
	if not has_points(i):
		return closest_on_segment(Vector2i(x_pos[i], y_pos[i]), end_point(i), px, py)
	var best := point(i, 0)
	var best_d2 := -1
	for k in point_count[i] - 1:
		if is_gap(i, k):
			continue
		var c := closest_on_segment(point(i, k), point(i, k + 1), px, py)
		var d2 := (c.x - px) * (c.x - px) + (c.y - py) * (c.y - py)
		if best_d2 == -1 or d2 < best_d2:
			best = c
			best_d2 = d2
	return best

# Test for a point near a segment
static func segment_hit(a: Vector2i, b: Vector2i, px: int, py: int, reach: int) -> bool:
	var c := closest_on_segment(a, b, px, py)
	var ddx := px - c.x
	var ddy := py - c.y
	return ddx * ddx + ddy * ddy <= reach * reach

@warning_ignore("integer_division")
# Closest point of a segment
static func closest_on_segment(a: Vector2i, b: Vector2i, px: int, py: int) -> Vector2i:
	var abx := b.x - a.x
	var aby := b.y - a.y
	var apx := px - a.x
	var apy := py - a.y
	var len2 := abx * abx + aby * aby
	var cx := a.x
	var cy := a.y
	if len2 > 0:
		var t := clampi(apx * abx + apy * aby, 0, len2)
		# Closest point = a + ab * t / len2 (fits in 64 bits for field-sized segments)
		cx += abx * t / len2
		cy += aby * t / len2
	return Vector2i(cx, cy)

# ---------------------------------------------------------------------------
# Groups (X instructions). group -1 = every laser.
# ---------------------------------------------------------------------------

# Removes a group of lasers
func group_clear(g: int) -> void:
	if core_lasers():
		if is_used.find(1) != -1:   # (no laser: no call)
			ClassDB.class_call_static(&"BulletCore", &"group_clear", self, g, BulletManager.CORE_CONSTANTS)
		return
	for i in MAX_LASERS:
		if is_used[i] and (g == -1 or group[i] == g):
			is_used[i] = 0

# Freezes a group of lasers
func group_freeze(g: int, frames: int) -> void:
	if core_lasers():
		if is_used.find(1) != -1:
			ClassDB.class_call_static(&"BulletCore", &"group_freeze", self, g, frames, BulletManager.CORE_CONSTANTS)
		return
	for i in MAX_LASERS:
		if is_used[i] and (g == -1 or group[i] == g):
			freeze[i] = maxi(frames, 0)

# Test for a laser in a group
func in_group(i: int, g: int) -> bool:
	return is_used[i] == 1 and (g == -1 or group[i] == g)

# Applies a step to a whole group of lasers (XSQ)
func group_step(g: int, step_kind: int, frames: int, a: int, b: int) -> void:
	if core_lasers():
		if is_used.find(1) != -1:
			ClassDB.class_call_static(&"BulletCore", &"laser_group_step", self, player, g, step_kind, frames, a, b,
					Math.sin_table, Math.atan_table, BulletManager.CORE_CONSTANTS)
		return
	for i in MAX_LASERS:
		if in_group(i, g):
			apply_step(i, step_kind, frames, a, b)

# Applies a step to one laser, now (LSQ)
func apply_step(i: int, step_kind: int, frames: int, a: int, b: int) -> void:
	match step_kind:
		ECLNames.Steps.SPEED:
			speed[i] = maxi(a, 0)
		ECLNames.Steps.TURN:
			angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
		ECLNames.Steps.ANGLE:
			angle[i] = a & GameBoard.ANGLE_MASK
		ECLNames.Steps.AIM:
			angle[i] = aim_angle(i)
			if a > 0 and kind[i] != Kind.FIXED:
				speed[i] = a
		ECLNames.Steps.LOOK:
			color[i] = b
		ECLNames.Steps.POP:
			queue_event(i, a)
			is_used[i] = 0
		ECLNames.Steps.EMIT:
			queue_event(i, a)
		ECLNames.Steps.SIZE:
			tween_scale(i, a, frames)
		ECLNames.Steps.FADE:
			tween_alpha(i, a, frames)
		ECLNames.Steps.GHOST:
			ghost[i] = Ghosts.change(age[i], ghost[i], a != 0, frames)

# ---------------------------------------------------------------------------
# Orders to one laser (LTU, LTT, LAM, LMV, LEN). A new one replaces the last
# one of the same kind. frames 0 = at once
# ---------------------------------------------------------------------------

# Turns a laser by an angle (more than a full turn is fine)
func turn_laser(i: int, by: int, frames: int) -> void:
	if frames <= 0:
		angle[i] = (angle[i] + by) & GameBoard.ANGLE_MASK
		turn_frames[i] = 0
		return
	turn_left[i] = by
	turn_frames[i] = frames
	is_ordered[i] = 1

# Turns a laser to an angle, the short way around
@warning_ignore("integer_division")
func turn_laser_to(i: int, target: int, frames: int) -> void:
	var half := GameBoard.ANGLE_UNIT / 2
	turn_laser(i, ((target - angle[i] + half) & GameBoard.ANGLE_MASK) - half, frames)

# Moves the origin of a beam, which stops following its enemy. The lasers that
# fly go on their own way
func move_laser(i: int, x: int, y: int, frames: int) -> void:
	if kind[i] != Kind.FIXED:
		return
	attached[i] = 0
	if frames <= 0:
		x_pos[i] = x
		y_pos[i] = y
		move_frames[i] = 0
		return
	move_x[i] = x
	move_y[i] = y
	move_frames[i] = frames
	is_ordered[i] = 1

# Ends a laser: a beam thins out as usual, and no longer hurts. Still a
# warning line, or flying: it's gone at once
func end_laser(i: int) -> void:
	if kind[i] != Kind.FIXED or age[i] < warn[i]:
		is_used[i] = 0
	else:
		active[i] = mini(active[i], age[i] - warn[i])
