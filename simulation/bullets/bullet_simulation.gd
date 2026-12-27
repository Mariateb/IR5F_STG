extends BulletState
class_name BulletSimulation

# ---------------------------------------------------------------------------
# What a bullet does every frame: the GDScript version of the simulation.
#
# With the BulletCore extension, bullet_core.cpp runs this same logic
# compiled (BulletManager.step() picks which one runs). This file stays the
# reference: it runs when the extension is missing, and the C++ version is
# checked against it frame by frame. A change to how bullets move must be
# made in both.
#
# Order of one frame, per bullet (simulate()):
#   freeze -> age -> size/opacity tweens -> delay -> acceleration, turning
#   -> step list -> velocity -> move (orbit, or gravity + walls) -> reaction
#   -> despawn when far outside the field
# Then bullets orbiting other bullets move last, so they follow their
# parent's new position.
# ---------------------------------------------------------------------------

@warning_ignore("integer_division")
# (GDSCRIPT TWIN) Simulates one frame of the bullets
func simulate() -> void:
	enemies = enemies_ref.get_ref() if enemies_ref != null else null
	deferred.clear()
	if bullet_reactions:
		build_group_members()
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # next live bullet (skips free slots natively)
		if i == -1:
			break
		# Frozen by XFZ: nothing happens, not even aging
		if freeze[i] > 0:
			freeze[i] -= 1
			continue
		age[i] += 1

		# Size and opacity tweens (they run during BDL too, for fade-ins)
		if scale_frames[i] > 0:
			scale[i] += (scale_target[i] - scale[i]) / scale_frames[i]
			scale_frames[i] -= 1
		if alpha_frames[i] > 0:
			alpha[i] += (alpha_target[i] - alpha[i]) / alpha_frames[i]
			alpha_frames[i] -= 1

		# Delay: stay in place
		if delay[i] > 0:
			delay[i] -= 1
			continue

		var changed := false

		# Acceleration (frames: -1 = forever)
		if accel_frames[i] != 0:
			speed[i] += accel[i]
			if accel[i] < 0 and speed[i] <= 0:
				speed[i] = 0
				accel_frames[i] = 0
			elif accel_frames[i] > 0:
				accel_frames[i] -= 1
			changed = true

		# Angular velocity (frames: -1 = forever)
		if turn_frames[i] != 0:
			angle[i] = (angle[i] + turn[i]) & GameBoard.ANGLE_MASK
			if turn_frames[i] > 0:
				turn_frames[i] -= 1
			changed = true

		# Step list
		if step_index[i] < step_count[i]:
			if run_steps(i):
				changed = true
			if is_used[i] == 0:   # popped
				continue

		if changed and not is_following(i):
			calc_velocity(i)

		if orbit_mode[i] == OrbitMode.FOLLOW_BULLET:
			# Moved after every other bullet, so it follows where its parent is now
			deferred.append(i)
			continue
		elif orbit_mode[i] != OrbitMode.NONE:
			# Orbit: polar movement around a center, no gravity or walls
			move_orbit(i)
		else:
			# Gravity
			if gx[i] != 0 or gy[i] != 0:
				gvx[i] += gx[i]
				gvy[i] += gy[i]

			x_pos[i] += dx[i] + gvx[i] / GRAVITY_SHIFT
			y_pos[i] += dy[i] + gvy[i] / GRAVITY_SHIFT

			# Walls
			if wall_count[i] > 0:
				handle_walls(i)

		if near[i] > 0 and not is_harmless(i) and burst_near_player(i):
			continue
		if react_kind[i] != 0:
			react(i)
			if is_used[i] == 0:
				continue
		var r := hit_radius(i) + GameBoard.DESPAWN_MARGIN
		if x_pos[i] < -r or x_pos[i] > GameBoard.FIELD_WIDTH + r or y_pos[i] < -r or y_pos[i] > GameBoard.FIELD_HEIGHT + r:
			is_used[i] = 0

	# Bullets orbiting bullets (in order: a satellite of a satellite still lags a frame)
	for k in deferred:
		move_orbit(k)
		var r := hit_radius(k) + GameBoard.DESPAWN_MARGIN
		if x_pos[k] < -r or x_pos[k] > GameBoard.FIELD_WIDTH + r or y_pos[k] < -r or y_pos[k] > GameBoard.FIELD_HEIGHT + r:
			is_used[k] = 0
	enemies = null


# ---------------------------------------------------------------------------
# Small operations on one bullet (also used by the group commands)
# ---------------------------------------------------------------------------

# Velocity from angle and speed
func calc_velocity(i: int) -> void:
	var velocity := Math.velocity(angle[i], speed[i])
	dx[i] = velocity.x
	dy[i] = velocity.y

# Hitbox radius, scaled with the sprite
@warning_ignore("integer_division")
# Hitbox radius with the bullet's size
func hit_radius(i: int) -> int:
	return radius[i] * scale[i] / NORMAL_SCALE

# Turns a bullet into another one, with the hitbox of its new type (like BST)
func set_look(i: int, p_type: int, p_color: int) -> void:
	type[i] = p_type
	color[i] = p_color
	radius[i] = BulletCatalog.hitbox_of(p_type)

# Test for a bullet that can't hit: in its spawn effect, or a ghost
func is_harmless(i: int) -> bool:
	return not Ghosts.can_hit(age[i], spawn_frames[i])

# Makes a bullet a ghost, or solid again, over some frames
func set_ghost(i: int, on: bool, frames: int) -> void:
	spawn_frames[i] = Ghosts.change(age[i], spawn_frames[i], on, frames)


# ---------------------------------------------------------------------------
# Reactions (BRC)
# ---------------------------------------------------------------------------

# Lists the bullets of each group
func build_group_members() -> void:
	for g in MAX_GROUPS:
		group_members[g].clear()
	var i := -1
	while true:
		i = is_used.find(1, i + 1)
		if i == -1:
			break
		group_members[group[i]].append(i)

# Checks a bullet against lasers or bullets (BRC)
func react(i: int) -> void:
	var g := react_group[i]
	if react_target[i] == ECLNames.Targets.LASERS:
		if lasers == null:
			return
		for l in LaserManager.MAX_LASERS:
			if lasers.is_used[l] == 0 or not lasers.is_harmful(l) or (g != -1 and lasers.group[l] != g):
				continue
			var near := lasers.nearest_point(l, x_pos[i], y_pos[i])
			if touch(i, near.x, near.y, hit_radius(i) + lasers.current_width(l) / 2):
				return
	else:
		var first := 0 if g == -1 else g
		var last := MAX_GROUPS - 1 if g == -1 else g
		for gg in range(first, last + 1):
			for j in group_members[gg]:
				if j == i or is_used[j] == 0:
					continue
				if touch(i, x_pos[j], y_pos[j], hit_radius(i) + hit_radius(j)):
					return

# If bullet i is within reach of point (px, py), reacts. Returns true if it reacted.
@warning_ignore("integer_division")
# Reflects or bursts a bullet on contact
func touch(i: int, px: int, py: int, reach: int) -> bool:
	var ddx := x_pos[i] - px
	var ddy := y_pos[i] - py
	var d2 := ddx * ddx + ddy * ddy
	if d2 > reach * reach:
		return false
	if react_kind[i] - 1 == ECLNames.Reactions.BURST:
		queue_event(i, react_value[i])
		is_used[i] = 0
		return true
	# REFLECT: only when moving toward the point, like a mirror
	detach_orbit(i)
	var dot := dx[i] * ddx + dy[i] * ddy
	if dot >= 0 or d2 == 0:
		return false
	var new_dx := dx[i] - 2 * dot * ddx / d2
	var new_dy := dy[i] - 2 * dot * ddy / d2
	angle[i] = Math.iatan2(new_dx, new_dy)
	calc_velocity(i)
	return true


# ---------------------------------------------------------------------------
# Orbits, events, step lists, tweens, walls
# ---------------------------------------------------------------------------

# Orbiting bullet: the radius grows by its speed, the polar angle by the spin.
# dx/dy are kept as the actual motion (used to draw AIMED sprites).
@warning_ignore("integer_division")
# Moves an orbiting bullet
func move_orbit(i: int) -> void:
	if orbit_mode[i] == OrbitMode.FOLLOW and enemies != null and owner[i] != -1:
		var o := owner[i]
		if enemies.is_used[o] and enemies.generation[o] == owner_gen[i]:
			orbit_cx[i] = enemies.x_pos[o]
			orbit_cy[i] = enemies.y_pos[o]
	elif orbit_mode[i] == OrbitMode.FOLLOW_BULLET:
		var p := parent_bullet[i]
		if is_used[p] and generation[p] == parent_bullet_gen[i]:
			orbit_cx[i] = x_pos[p]
			orbit_cy[i] = y_pos[p]
		else:
			# The parent is gone: fly off the way it was going
			detach_orbit(i)
			x_pos[i] += dx[i]
			y_pos[i] += dy[i]
			return
	orbit_r[i] = maxi(orbit_r[i] + speed[i], 0)
	angle[i] = (angle[i] + orbit_spin[i]) & GameBoard.ANGLE_MASK
	var new_x: int = orbit_cx[i] + Math.icos(angle[i]) * orbit_r[i] / GameBoard.TRIG_SCALE
	var new_y: int = orbit_cy[i] + Math.isin(angle[i]) * orbit_r[i] / GameBoard.TRIG_SCALE
	dx[i] = new_x - x_pos[i]
	dy[i] = new_y - y_pos[i]
	x_pos[i] = new_x
	y_pos[i] = new_y

# Stops orbiting, goes straight
func detach_orbit(i: int) -> void:
	if orbit_mode[i] == OrbitMode.NONE:
		return
	orbit_mode[i] = OrbitMode.NONE
	if dx[i] != 0 or dy[i] != 0:
		angle[i] = Math.iatan2(dx[i], dy[i])
		speed[i] = Math.isqrt(dx[i] * dx[i] + dy[i] * dy[i])

# Queues a bullet event
func queue_event(i: int, param: int) -> void:
	queue_event_at(i, event_address[i], param)

# Queues an event of a bullet at a label (address + 1, 0 = none)
func queue_event_at(i: int, address: int, param: int) -> void:
	if address == 0 or owner[i] == -1:
		return
	events.append_array([owner[i], owner_gen[i], address - 1, x_pos[i], y_pos[i], angle[i], speed[i], param, color[i], i, generation[i], 0])

# Bursts a bullet that's close enough to the player (BNP). True if it did
func burst_near_player(i: int) -> bool:
	var to_x := player.x_pos - x_pos[i]
	var to_y := player.y_pos - y_pos[i]
	if to_x * to_x + to_y * to_y > near[i] * near[i]:
		return false
	queue_event(i, 0)
	is_used[i] = 0
	return true

# Runs the bullet's current step. Returns true if its speed or angle changed.
# A step's instant part (SPEED, TURN, ANGLE, AIM, LOOK) happens on its first frame,
# its continuous part (ACCEL, CURVE) on each of its frames. Steps with 0 frames
# finish immediately, and the next step starts in the same frame.
@warning_ignore("integer_division")
# Runs the bullet's steps (BSQ)
func run_steps(i: int) -> bool:
	var changed := false
	while step_index[i] < step_count[i]:
		var base := (step_list[i] * MAX_STEPS + step_index[i]) * STEP_SIZE
		var kind := step_lists[base]
		var frames := step_lists[base + 1]
		var a := step_lists[base + 2]
		var b := step_lists[base + 3]

		if kind == ECLNames.Steps.FOLLOW and frames > 0:
			if step_timer[i] < frames:
				if step_timer[i] == 0:
					detach_orbit(i)
				follow_path(i, a, b, frames)
				step_timer[i] += 1
				break
			# Over: it goes on as before, and the next step starts now
			step_index[i] += 1
			step_timer[i] = 0
			changed = true
			continue

		if step_timer[i] == 0:
			match kind:
				ECLNames.Steps.SPEED:
					speed[i] = maxi(a, 0)
					changed = true
				ECLNames.Steps.TURN:
					angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
					changed = true
				ECLNames.Steps.ANGLE:
					angle[i] = a & GameBoard.ANGLE_MASK
					changed = true
				ECLNames.Steps.AIM:
					detach_orbit(i)
					angle[i] = Math.iatan2(player.x_pos - x_pos[i], player.y_pos - y_pos[i])
					if a > 0:
						speed[i] = a
					changed = true
				ECLNames.Steps.LOOK:
					set_look(i, a, b)
				ECLNames.Steps.POP:
					queue_event(i, a)
					is_used[i] = 0
					return changed
				ECLNames.Steps.SIZE:
					start_tween_scale(i, a, frames)
				ECLNames.Steps.FADE:
					start_tween_alpha(i, a, frames)
				ECLNames.Steps.GHOST:
					set_ghost(i, a != 0, frames)

		if frames > 0:
			match kind:
				ECLNames.Steps.ACCEL:
					speed[i] = maxi(speed[i] + a, 0)
					changed = true
				ECLNames.Steps.CURVE:
					angle[i] = (angle[i] + a) & GameBoard.ANGLE_MASK
					changed = true
				ECLNames.Steps.HOME:
					detach_orbit(i)
					var target := Math.iatan2(player.x_pos - x_pos[i], player.y_pos - y_pos[i])
					# Shortest turn to the target angle
					var diff := ((target - angle[i] + GameBoard.ANGLE_UNIT / 2) & GameBoard.ANGLE_MASK) - GameBoard.ANGLE_UNIT / 2
					angle[i] = (angle[i] + clampi(diff, -a, a)) & GameBoard.ANGLE_MASK
					changed = true

		# EMIT: an event on the first frame, then every A frames while the step lasts
		if kind == ECLNames.Steps.EMIT:
			if step_timer[i] == 0 or (a > 0 and step_timer[i] % a == 0):
				queue_event(i, b)

		step_timer[i] += 1
		if step_timer[i] < frames:
			break
		step_index[i] += 1
		step_timer[i] = 0
		if frames > 0:
			break
	return changed

# Test for a bullet on a path this frame
func is_following(i: int) -> bool:
	return step_index[i] < step_count[i] and step_timer[i] > 0 and step_lists[(step_list[i] * MAX_STEPS + step_index[i]) * STEP_SIZE] == ECLNames.Steps.FOLLOW

# Velocity of a bullet for one frame of a path, turned to its direction.
# side: -1 flips it (mirrored shots)
@warning_ignore("integer_division")
func follow_path(i: int, path: int, side: int, frames: int) -> void:
	var from := path_point(path, step_timer[i], frames)
	var to := path_point(path, step_timer[i] + 1, frames)
	var c := Math.icos(angle[i])
	var s := Math.isin(angle[i])
	dx[i] = (c * to.x - s * to.y * side) / GameBoard.TRIG_SCALE - (c * from.x - s * from.y * side) / GameBoard.TRIG_SCALE
	dy[i] = (s * to.x + c * to.y * side) / GameBoard.TRIG_SCALE - (s * from.x + c * from.y * side) / GameBoard.TRIG_SCALE

# Where a path is, n frames out of `frames` along it
@warning_ignore("integer_division")
func path_point(path: int, n: int, frames: int) -> Vector2i:
	var k := n * PATH_STEPS / frames
	var rest := n * PATH_STEPS % frames
	var p := path * PATH_SIZE + 2 * k
	if rest == 0:
		return Vector2i(paths[p], paths[p + 1])
	return Vector2i(paths[p] + (paths[p + 2] - paths[p]) * rest / frames, paths[p + 1] + (paths[p + 3] - paths[p + 1]) * rest / frames)

# (GDSCRIPT TWIN) What the areas do to the bullets in one frame, before they
# move. rows: BulletAreas.Param.COUNT numbers for each area. All of them are
# tested where the bullet is, then it's moved once: where zones touch, it can't
# be sent back and forth between them
@warning_ignore("integer_division")
func apply_areas_gd(rows: PackedInt32Array) -> void:
	var i := is_used.find(1)
	while i != -1:
		if freeze[i] == 0 and delay[i] == 0:
			apply_areas_to(i, rows)
		i = is_used.find(1, i + 1)

@warning_ignore("integer_division")
func apply_areas_to(i: int, rows: PackedInt32Array) -> void:
	var orbits := orbit_mode[i] != OrbitMode.NONE
	var share := NORMAL_SCALE   # of its speed. In several zones they multiply
	for row in range(0, rows.size(), BulletAreas.Param.COUNT):
		var g := rows[row + BulletAreas.Param.GROUP]
		if g != -1 and group[i] != g:
			continue
		var to_x := rows[row + BulletAreas.Param.X] - x_pos[i]
		var to_y := rows[row + BulletAreas.Param.Y] - y_pos[i]
		var reach := rows[row + BulletAreas.Param.RADIUS]
		var d2 := to_x * to_x + to_y * to_y
		if rows[row + BulletAreas.Param.KIND] == BulletAreas.Kind.ATTRACT:
			if d2 > 0 and (reach <= 0 or d2 <= reach * reach) and not orbits:
				var d := Math.isqrt(d2)
				var strength := rows[row + BulletAreas.Param.STRENGTH]
				gvx[i] += to_x * strength * GRAVITY_SHIFT / d
				gvy[i] += to_y * strength * GRAVITY_SHIFT / d
			continue
		var box_w := rows[row + BulletAreas.Param.WIDTH]
		if (absi(to_x) * 2 > box_w or absi(to_y) * 2 > rows[row + BulletAreas.Param.HEIGHT]) if box_w > 0 else d2 > reach * reach:
			continue
		if rows[row + BulletAreas.Param.COLOR] >= 0:
			color[i] = rows[row + BulletAreas.Param.COLOR]
		if rows[row + BulletAreas.Param.BURST] != 0 and not is_harmless(i):
			queue_event(i, 0)
			is_used[i] = 0
			return
		share = share * rows[row + BulletAreas.Param.SPEED] / NORMAL_SCALE
	if share != NORMAL_SCALE and not orbits:
		# It's about to move by its velocity: take back (or add) a part of it
		x_pos[i] += (dx[i] + gvx[i] / GRAVITY_SHIFT) * (share - NORMAL_SCALE) / NORMAL_SCALE
		y_pos[i] += (dy[i] + gvy[i] / GRAVITY_SHIFT) * (share - NORMAL_SCALE) / NORMAL_SCALE

# Changes the size over some frames
func start_tween_scale(i: int, target: int, frames: int) -> void:
	target = maxi(target, 0)
	if frames <= 0:
		scale[i] = target
		scale_frames[i] = 0
	else:
		scale_target[i] = target
		scale_frames[i] = frames

# Changes the opacity over some frames
func start_tween_alpha(i: int, target: int, frames: int) -> void:
	target = clampi(target, 0, OPAQUE)
	if frames <= 0:
		alpha[i] = target
		alpha_frames[i] = 0
	else:
		alpha_target[i] = target
		alpha_frames[i] = frames

# Bounces when the edge of its picture reaches a wall, and only on its way out:
# one fired next to a wall can leave it. True if it did
@warning_ignore("integer_division")
func bounce_with_edge(i: int) -> bool:
	var w := walls[i]
	var r := BulletCatalog.EDGE[clampi(type[i], 0, BulletCatalog.EDGE.size() - 1)] * scale[i] / NORMAL_SCALE
	var move_x := dx[i] + gvx[i] / GRAVITY_SHIFT
	var move_y := dy[i] + gvy[i] / GRAVITY_SHIFT
	var far_x := GameBoard.FIELD_WIDTH - r
	var far_y := GameBoard.FIELD_HEIGHT - r
	var hit_x := (w & WALL_LEFT and move_x < 0 and x_pos[i] < r) or (w & WALL_RIGHT and move_x > 0 and x_pos[i] > far_x)
	var hit_y := (w & WALL_TOP and move_y < 0 and y_pos[i] < r) or (w & WALL_BOTTOM and move_y > 0 and y_pos[i] > far_y)
	if hit_x:
		x_pos[i] = mirror_edge(x_pos[i], move_x, r if move_x < 0 else far_x)
		angle[i] = (GameBoard.ANGLE_UNIT / 2 - angle[i]) & GameBoard.ANGLE_MASK
		gvx[i] = -gvx[i]
	if hit_y:
		y_pos[i] = mirror_edge(y_pos[i], move_y, r if move_y < 0 else far_y)
		angle[i] = (-angle[i]) & GameBoard.ANGLE_MASK
		gvy[i] = -gvy[i]
	if hit_x or hit_y:
		calc_velocity(i)
	return hit_x or hit_y

# Where it is after bouncing at `limit`. Already past it before this move (fired
# there, or it grew): it stays where it is instead of jumping
static func mirror_edge(at: int, move: int, limit: int) -> int:
	var was_past := at - move < limit if move < 0 else at - move > limit
	return at if was_past else 2 * limit - at

@warning_ignore("integer_division")
# Bounces or wraps on walls
func handle_walls(i: int) -> void:
	var w := walls[i]
	var hit := false
	if wall_mode[i] == WallMode.BOUNCE:
		if w & WALL_LEFT and x_pos[i] < 0:
			x_pos[i] = -x_pos[i]
			angle[i] = (GameBoard.ANGLE_UNIT / 2 - angle[i]) & GameBoard.ANGLE_MASK
			gvx[i] = -gvx[i]
			hit = true
		elif w & WALL_RIGHT and x_pos[i] > GameBoard.FIELD_WIDTH:
			x_pos[i] = 2 * GameBoard.FIELD_WIDTH - x_pos[i]
			angle[i] = (GameBoard.ANGLE_UNIT / 2 - angle[i]) & GameBoard.ANGLE_MASK
			gvx[i] = -gvx[i]
			hit = true
		if w & WALL_TOP and y_pos[i] < 0:
			y_pos[i] = -y_pos[i]
			angle[i] = (-angle[i]) & GameBoard.ANGLE_MASK
			gvy[i] = -gvy[i]
			hit = true
		elif w & WALL_BOTTOM and y_pos[i] > GameBoard.FIELD_HEIGHT:
			y_pos[i] = 2 * GameBoard.FIELD_HEIGHT - y_pos[i]
			angle[i] = (-angle[i]) & GameBoard.ANGLE_MASK
			gvy[i] = -gvy[i]
			hit = true
		if hit:
			calc_velocity(i)
	elif wall_mode[i] == WallMode.BOUNCE_EDGE:
		hit = bounce_with_edge(i)
	elif wall_mode[i] == WallMode.WRAP:
		var r := hit_radius(i)
		if w & WALL_LEFT and x_pos[i] < -r:
			x_pos[i] += GameBoard.FIELD_WIDTH + 2 * r
			hit = true
		elif w & WALL_RIGHT and x_pos[i] > GameBoard.FIELD_WIDTH + r:
			x_pos[i] -= GameBoard.FIELD_WIDTH + 2 * r
			hit = true
		if w & WALL_TOP and y_pos[i] < -r:
			y_pos[i] += GameBoard.FIELD_HEIGHT + 2 * r
			hit = true
		elif w & WALL_BOTTOM and y_pos[i] > GameBoard.FIELD_HEIGHT + r:
			y_pos[i] -= GameBoard.FIELD_HEIGHT + 2 * r
			hit = true
	if hit:
		wall_count[i] -= 1
		if wall_mode[i] != WallMode.WRAP:
			queue_event_at(i, bounce_event[i], wall_count[i])
