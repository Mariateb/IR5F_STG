extends EnemyState
class_name EnemyMovement

# ---------------------------------------------------------------------------
# How entities move: enemies, bosses, objects, items, and the player when a
# script moves it. The player is slot PLAYER_SLOT of the movement arrays, right
# after the enemies, so it follows the same orders (move_player).
#
# Moving freely (Move.VELOCITY), an entity has what a bullet has, with the same
# units and the same results: acceleration, turning, homing, gravity, and the
# edges of the field to bounce on or wrap around (BulletSimulation.simulate is
# the bullets' version: a change here goes there too, and into BulletCore).
# On a path (to a place, along a curve, around something), it follows it
# exactly: gravity and bounces wait until it's over.
# ---------------------------------------------------------------------------

const PLAYER_NUMBER := -2   # the player, for EOR and the functions about an entity
const SELF_NUMBER := -1     # whoever runs the script, for the functions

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
	turn_frames[enemy] = -1
	accel_frames[enemy] = -1
	home_frames[enemy] = 0
	has_gravity[enemy] = 1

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
	leave_free_flight(enemy)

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
	var ends := shape_points(curve_owner(enemy), shape, [shape[Shape.START], shape[Shape.END]])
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
	leave_free_flight(enemy)

# --- Free flight ------------------------------------------------------------

# Falling starts again after a path or an orbit
func leave_free_flight(enemy: int) -> void:
	fall_x[enemy] = 0
	fall_y[enemy] = 0
	home_frames[enemy] = 0
	has_gravity[enemy] = 1

# Out of its path, going on the way it was going
func back_to_free_flight(enemy: int) -> void:
	has_gravity[enemy] = 1
	if move_mode[enemy] == Move.VELOCITY:
		return
	set_velocity(enemy, Math.iatan2(dx[enemy], dy[enemy]) if dx[enemy] != 0 or dy[enemy] != 0 else angle[enemy],
			Math.isqrt(dx[enemy] * dx[enemy] + dy[enemy] * dy[enemy]))

# What its class says about its movement: move() starts from there (MST)
func start_from_settings(enemy: int) -> void:
	accel[enemy] = own_accel[enemy]
	accel_frames[enemy] = own_accel_frames[enemy]
	turn[enemy] = own_turn[enemy]
	turn_frames[enemy] = own_turn_frames[enemy]

# Stops everything, gravity too, until it's told to move again
func stop_moving(enemy: int) -> void:
	set_velocity(enemy, angle[enemy], 0)
	fall_x[enemy] = 0
	fall_y[enemy] = 0
	has_gravity[enemy] = 0

# Constant pull, like the bullets' (BulletManager.setup)
@warning_ignore("integer_division")
func set_gravity(enemy: int, strength: int, direction: int) -> void:
	gravity_x[enemy] = Math.icos(direction) * strength / BulletManager.GRAVITY_SHIFT
	gravity_y[enemy] = Math.isin(direction) * strength / BulletManager.GRAVITY_SHIFT
	has_gravity[enemy] = 1

# What it does at the edges of the field (a BulletState.WallMode), how many times
func set_edges(enemy: int, mode: int, sides: int, count: int) -> void:
	if mode == BulletState.WallMode.BOUNCE_EDGE:   # it always bounces with its edge
		mode = BulletState.WallMode.BOUNCE
	edge_mode[enemy] = mode if count > 0 else BulletState.WallMode.NONE
	edge_sides[enemy] = sides
	edge_count[enemy] = maxi(count, 0)

# Nothing of the movement of whoever had this slot is left
func reset_movement(enemy: int) -> void:
	fall_x[enemy] = 0
	fall_y[enemy] = 0
	top_speed[enemy] = 0
	own_accel[enemy] = 0
	own_accel_frames[enemy] = -1
	own_turn[enemy] = 0
	own_turn_frames[enemy] = -1
	set_gravity(enemy, 0, 0)
	set_edges(enemy, 0, 0, 0)
	hits_walls[enemy] = 0
	bounce_label[enemy] = -1

# One frame of free flight: only computes dx and dy
@warning_ignore("integer_division")
func fly_freely(i: int) -> void:
	if home_frames[i] != 0:
		var half := GameBoard.ANGLE_UNIT / 2
		var target := Math.iatan2(player.x_pos - x_pos[i], player.y_pos - y_pos[i])
		var diff := ((target - angle[i] + half) & GameBoard.ANGLE_MASK) - half
		angle[i] = (angle[i] + clampi(diff, -home_turn[i], home_turn[i])) & GameBoard.ANGLE_MASK
		if home_frames[i] > 0:
			home_frames[i] -= 1
	if accel[i] != 0 and accel_frames[i] != 0:
		speed[i] += accel[i]
		if accel_frames[i] > 0:
			accel_frames[i] -= 1
		if accel[i] < 0 and speed[i] < 0:
			speed[i] = 0
			accel[i] = 0
		if top_speed[i] > 0:
			speed[i] = mini(speed[i], top_speed[i])
	if turn[i] != 0 and turn_frames[i] != 0:
		angle[i] = (angle[i] + turn[i]) & GameBoard.ANGLE_MASK
		if turn_frames[i] > 0:
			turn_frames[i] -= 1
	var velocity := Math.velocity(angle[i], speed[i])
	if has_gravity[i] == 1:
		fall_x[i] += gravity_x[i]
		fall_y[i] += gravity_y[i]
	dx[i] = velocity.x + fall_x[i] / BulletManager.GRAVITY_SHIFT
	dy[i] = velocity.y + fall_y[i] / BulletManager.GRAVITY_SHIFT

# --- Edges and walls --------------------------------------------------------

# Bounces on the edges of the field (for the player: of where it can go), or
# comes back on the other side. An entity bounces with its edge, and only when
# it's going out: one that comes in from outside isn't sent back
func meet_edges(i: int) -> void:
	var r := 0 if i == PLAYER_SLOT else radius[i]
	var left := 0
	var top := 0
	var right := GameBoard.FIELD_WIDTH
	var bottom := GameBoard.FIELD_HEIGHT
	if i == PLAYER_SLOT:
		left = player.area[0]
		top = player.area[1]
		right = player.area[2]
		bottom = player.area[3]
	var sides := edge_sides[i]
	if edge_mode[i] == BulletState.WallMode.BOUNCE:
		var hit := false
		if sides & BulletState.WALL_LEFT and x_pos[i] < left + r and dx[i] < 0:
			x_pos[i] = 2 * (left + r) - x_pos[i]
			turn_back(i, true)
			hit = true
		elif sides & BulletState.WALL_RIGHT and x_pos[i] > right - r and dx[i] > 0:
			x_pos[i] = 2 * (right - r) - x_pos[i]
			turn_back(i, true)
			hit = true
		if sides & BulletState.WALL_TOP and y_pos[i] < top + r and dy[i] < 0:
			y_pos[i] = 2 * (top + r) - y_pos[i]
			turn_back(i, false)
			hit = true
		elif sides & BulletState.WALL_BOTTOM and y_pos[i] > bottom - r and dy[i] > 0:
			y_pos[i] = 2 * (bottom - r) - y_pos[i]
			turn_back(i, false)
			hit = true
		if hit:
			count_bounce(i)
	elif edge_mode[i] == BulletState.WallMode.WRAP:
		var from := Vector2i(x_pos[i], y_pos[i])
		if sides & BulletState.WALL_LEFT and x_pos[i] < left - r and dx[i] < 0:
			x_pos[i] += right - left + 2 * r
		elif sides & BulletState.WALL_RIGHT and x_pos[i] > right + r and dx[i] > 0:
			x_pos[i] -= right - left + 2 * r
		if sides & BulletState.WALL_TOP and y_pos[i] < top - r and dy[i] < 0:
			y_pos[i] += bottom - top + 2 * r
		elif sides & BulletState.WALL_BOTTOM and y_pos[i] > bottom + r and dy[i] > 0:
			y_pos[i] -= bottom - top + 2 * r
		if from != Vector2i(x_pos[i], y_pos[i]):
			edge_count[i] -= 1

# Goes the other way, sideways or up and down
@warning_ignore("integer_division")
func turn_back(i: int, sideways: bool) -> void:
	if sideways:
		angle[i] = (GameBoard.ANGLE_UNIT / 2 - angle[i]) & GameBoard.ANGLE_MASK
		fall_x[i] = -fall_x[i]
		dx[i] = -dx[i]
	else:
		angle[i] = -angle[i] & GameBoard.ANGLE_MASK
		fall_y[i] = -fall_y[i]
		dy[i] = -dy[i]

# One bounce less, and its on_bounce runs (the player's: on_player_bounce)
func count_bounce(i: int) -> void:
	edge_count[i] -= 1
	if i == PLAYER_SLOT:
		player_events |= 1 << ECLParser.PlayerEvents.PLAYER_BOUNCE
	elif bounce_label[i] >= 0 and dying[i] == 0:
		start_thread(i, bounce_label[i])

# Something solid pushed it back by this much: it bounces if it can, or else
# it doesn't go on that way (it lands, it slides along a wall)
@warning_ignore("integer_division")
func meet_wall(i: int, by: Vector2i) -> void:
	if move_mode[i] != Move.VELOCITY:
		return
	var into_x := by.x != 0 and dx[i] != 0 and (dx[i] < 0) != (by.x < 0)
	var into_y := by.y != 0 and dy[i] != 0 and (dy[i] < 0) != (by.y < 0)
	if not into_x and not into_y:
		return
	if edge_mode[i] == BulletState.WallMode.BOUNCE and edge_count[i] > 0:
		if into_x:
			turn_back(i, true)
		if into_y:
			turn_back(i, false)
		count_bounce(i)
		return
	var velocity := Math.velocity(angle[i], speed[i])
	if into_x:
		fall_x[i] = 0
		dx[i] = 0
	if into_y:
		fall_y[i] = 0
		dy[i] = 0
	if (into_x and velocity.x != 0) or (into_y and velocity.y != 0):
		var along_x := 0 if into_x else velocity.x
		var along_y := 0 if into_y else velocity.y
		speed[i] = absi(along_x + along_y)   # one of them is 0
		if speed[i] != 0:
			angle[i] = Math.iatan2(along_x, along_y)

# --- The player, moved by a script ------------------------------------------

# An enemy's script gives the player an order: it starts from where it is. The
# orders stop when that enemy is gone
func lead_player(enemy: int) -> void:
	x_pos[PLAYER_SLOT] = player.x_pos
	y_pos[PLAYER_SLOT] = player.y_pos
	if player_leader == -1:
		reset_movement(PLAYER_SLOT)
		set_velocity(PLAYER_SLOT, 0, 0)
	player_leader = enemy
	player_leader_gen = generation[enemy]

# The scripts' orders to the player are over
func release_player() -> void:
	player_leader = -1
	player.is_led = false

# One frame of the player's movement by a script, on top of the keys (those
# don't work on a path: PlayerState.is_led)
func move_player() -> void:
	if player_leader == -1:
		return
	if is_used[player_leader] == 0 or generation[player_leader] != player_leader_gen \
			or player.state == PlayerState.State.DEAD or player.state == PlayerState.State.GAME_OVER:
		release_player()
		return
	x_pos[PLAYER_SLOT] = player.x_pos
	y_pos[PLAYER_SLOT] = player.y_pos
	update_movement(PLAYER_SLOT)
	player.x_pos = x_pos[PLAYER_SLOT]
	player.y_pos = y_pos[PLAYER_SLOT]
	player.stay_in_area()
	meet_wall(PLAYER_SLOT, Vector2i(player.x_pos - x_pos[PLAYER_SLOT], player.y_pos - y_pos[PLAYER_SLOT]))
	player.is_led = move_mode[PLAYER_SLOT] != Move.VELOCITY

# Whose script computes a Curve class for this one
func curve_owner(i: int) -> int:
	return player_leader if i == PLAYER_SLOT else i

# --- Every frame ------------------------------------------------------------

@warning_ignore("integer_division")
# Simulates one frame of an enemy's movement
func update_movement(i: int) -> void:
	match move_mode[i]:
		Move.VELOCITY:
			fly_freely(i)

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
			var at := shape_points(curve_owner(i), shape, [shape[Shape.START] + (shape[Shape.END] - shape[Shape.START]) * t / GameBoard.TRIG_SCALE])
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
	if edge_count[i] > 0 and move_mode[i] == Move.VELOCITY:
		meet_edges(i)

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

# The places the bullets' events act from, carried by the camera
func carry_origins(by: Vector2i) -> void:
	var t := t_has_origin.find(1)
	while t != -1:
		t_origin_x[t] -= by.x
		t_origin_y[t] -= by.y
		t = t_has_origin.find(1, t + 1)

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
