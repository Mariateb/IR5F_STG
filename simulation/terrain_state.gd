extends RefCounted
class_name TerrainState

# ---------------------------------------------------------------------------
# What's solid, and levels bigger than the screen: the camera, the map drawn as
# text, the walls placed by scripts, and the enemies that are walls
# (EnemyState.wall_width).
#
# Everything in the game stays measured on the screen (0 to FIELD_WIDTH): the
# camera doesn't change where things are drawn, it carries them. When it moves
# 2 px to the right, what belongs to the level moves 2 px to the left:
#   - moved by a script (Camera.scroll, Camera.move_to), like the ship of a
#     scrolling shooter: the map, the walls and what is anchored to the level
#     (EnemyState.is_anchored: what came from the map). The player, the
#     bullets and the others stay where they are on the screen
#   - following the player (Camera.follow_player): everything, so the player
#     really walks through the level
#
# The map: rows of letters (TerrainState.read_map), TILE units each. A letter
# is empty, a wall with a look, or an enemy / object that comes in when the
# camera gets close.
# ---------------------------------------------------------------------------

const MAX_WALLS := 64
const PLAYER_SIZE := 4 * GameBoard.UNIT       # half the side of the player against walls (bigger than the hitbox)
const COME_IN := 48 * GameBoard.UNIT          # what's on the map comes in this far from the field
const NO_WALL := -2                           # in letter_wall (-1 is a plain wall)
const FIRST_LETTER := 65                      # 'A': letter number 0 of a compiled map
const MAX_LETTERS := 57                       # up to 'z'
const SOFT_MARGIN := 64 * GameBoard.UNIT      # bullets further than this outside don't touch walls

enum Bullets { STOP, BOUNCE, PASS }           # what a wall does to the enemies' bullets

# The camera: which point of the level is at the top left of the field
var camera_x := 0
var camera_y := 0
var from_x := 0              # Camera.move_to
var from_y := 0
var to_x := 0
var to_y := 0
var move_time := 0           # frames of the move, 0 = not moving
var move_age := 0
var move_easing := 0
var scroll_angle := 0        # Camera.scroll
var scroll_speed := 0
var is_following := false    # Camera.follow_player
var follow_left := 0         # how close to each side the player gets before the camera moves
var follow_top := 0
var limit := PackedInt32Array()   # x1 y1 x2 y2 of the level, empty = no limit

# The map
var map := -1                # its text in ECLScripts.strings, -1 = none
var tile := 32 * GameBoard.UNIT
var map_bullets := Bullets.STOP
var letter_wall := PackedInt32Array()     # per letter: the surface of a wall, -1 = plain, NO_WALL = not one
var letter_script := PackedInt32Array()   # per letter: the script of who it is, -1 = nobody
var letter_hp := PackedInt32Array()
var came_in := PackedByteArray()          # per thing of the map (Map.things): 1 once it came in

# Walls placed by scripts (the corners, on the screen)
var is_used := PackedByteArray()
var x1 := PackedInt32Array()
var y1 := PackedInt32Array()
var x2 := PackedInt32Array()
var y2 := PackedInt32Array()
var time := PackedInt32Array()      # frames left, 0 = as long as its enemy is there
var surface := PackedInt32Array()   # its look, -1 = plain
var bullets_do := PackedByteArray() # Bullets
var stops_shots := PackedByteArray()
var owner := PackedInt32Array()
var owner_gen := PackedInt32Array()

var is_crushed := false      # the player is stuck in a wall this frame: a hit

# Makes the wall pool
func _init() -> void:
	for array_name in ["is_used", "x1", "y1", "x2", "y2", "time", "surface", "bullets_do", "stops_shots", "owner", "owner_gen"]:
		var array = get(array_name)
		array.resize(MAX_WALLS)
		set(array_name, array)
	letter_wall.resize(MAX_LETTERS)
	letter_script.resize(MAX_LETTERS)
	letter_hp.resize(MAX_LETTERS)
	clear_map()

# ---------------------------------------------------------------------------
# The map
# ---------------------------------------------------------------------------

# A map, read once from its text: rows of letters separated by /
class Map:
	var columns := 0
	var rows := 0
	var cells := PackedByteArray()    # letter number + 1, 0 = nothing
	var things := PackedInt32Array()  # every cell with a letter: column, row, letter number

# The map of a text (kept with it: ECLScripts.made_from)
static func read_map(text: int) -> Map:
	if ECLScripts.made_from.has(text):
		return ECLScripts.made_from[text]
	var m := Map.new()
	var lines := ECLScripts.strings[text].split("/")
	m.rows = lines.size()
	for line in lines:
		m.columns = maxi(m.columns, line.length())
	m.cells.resize(m.columns * m.rows)
	for row in m.rows:
		for column in lines[row].length():
			var letter := lines[row].unicode_at(column) - FIRST_LETTER
			if letter >= 0 and letter < MAX_LETTERS:
				m.cells[row * m.columns + column] = letter + 1
				m.things.append_array([column, row, letter])
	ECLScripts.made_from[text] = m
	return m

# What the state's hash counts, as in EnemyState: the map by its text, who its
# letters are by their scripts' paths
func hash_value(name: String, value: Variant) -> Variant:
	match name:
		"map":
			return ECLScripts.strings[value] if value != -1 else ""
		"letter_script":
			return Array(value).map(ECLScripts.packed_key)
	return value

# Starts a map, the camera at a point of it. Its letters mean nothing yet
# (set_letter_wall, set_letter_enemy)
func load_map(text: int, p_tile: int, p_bullets: int, at_x: int, at_y: int) -> void:
	clear_map()
	map = text
	tile = maxi(p_tile, GameBoard.UNIT)
	map_bullets = clampi(p_bullets, 0, Bullets.size() - 1) as Bullets
	var m := read_map(text)
	@warning_ignore("integer_division")
	came_in.resize(m.things.size() / 3)
	limit = PackedInt32Array([0, 0, m.columns * tile, m.rows * tile])
	var start := limited(at_x, at_y)
	camera_x = start.x
	camera_y = start.y

# Forgets the map, and puts the camera back
func clear_map() -> void:
	map = -1
	letter_wall.fill(NO_WALL)
	letter_script.fill(-1)
	came_in = PackedByteArray()
	limit = PackedInt32Array()
	stop_camera()
	camera_x = 0
	camera_y = 0

# Size of the level, the field's without a map
func width() -> int:
	return GameBoard.FIELD_WIDTH if map == -1 else read_map(map).columns * tile

func height() -> int:
	return GameBoard.FIELD_HEIGHT if map == -1 else read_map(map).rows * tile

# The wall of a cell: its surface + 2 (1 is a plain wall, 2 is surface 0), 0 if it isn't one
func cell_wall(m: Map, column: int, row: int) -> int:
	if column < 0 or row < 0 or column >= m.columns or row >= m.rows:
		return 0
	var letter := m.cells[row * m.columns + column]
	if letter == 0 or letter_wall[letter - 1] == NO_WALL:
		return 0
	return letter_wall[letter - 1] + 2

# The things of the map near the field come in
@warning_ignore("integer_division")
func bring_in(enemies: EnemyManager) -> void:
	if map == -1:
		return
	var m := read_map(map)
	var next := came_in.find(0)
	while next != -1:
		var letter := m.things[next * 3 + 2]
		var x := m.things[next * 3] * tile + tile / 2 - camera_x
		var y := m.things[next * 3 + 1] * tile + tile / 2 - camera_y
		if letter_script[letter] == -1:
			came_in[next] = 1   # a wall, or a letter that means nothing
		elif x > -COME_IN and x < GameBoard.FIELD_WIDTH + COME_IN and y > -COME_IN and y < GameBoard.FIELD_HEIGHT + COME_IN:
			came_in[next] = 1
			enemies.bring_in_from_map(letter_script[letter], Vector2i(x, y), letter_hp[letter])
		next = came_in.find(0, next + 1) if next + 1 < came_in.size() else -1

# ---------------------------------------------------------------------------
# The camera
# ---------------------------------------------------------------------------

# Moves it to a point of the level
func move_camera(x: int, y: int, frames: int, easing: int) -> void:
	stop_camera()
	var end := limited(x, y)
	from_x = camera_x
	from_y = camera_y
	to_x = end.x
	to_y = end.y
	move_time = maxi(frames, 1)
	move_easing = easing

# Moves it all the time, at a speed
func scroll(angle: int, speed: int) -> void:
	stop_camera()
	scroll_angle = angle
	scroll_speed = speed

# Follows the player, who can walk freely this far from the sides
func follow(left: int, top: int) -> void:
	stop_camera()
	is_following = true
	@warning_ignore("integer_division")
	follow_left = clampi(left, 0, GameBoard.FIELD_WIDTH / 2)
	@warning_ignore("integer_division")
	follow_top = clampi(top, 0, GameBoard.FIELD_HEIGHT / 2)

# Stays where it is
func stop_camera() -> void:
	move_time = 0
	move_age = 0
	scroll_speed = 0
	is_following = false

# A place for the camera that doesn't show what's outside the level
func limited(x: int, y: int) -> Vector2i:
	if limit.is_empty():
		return Vector2i(x, y)
	return Vector2i(clampi(x, limit[0], maxi(limit[2] - GameBoard.FIELD_WIDTH, limit[0])),
			clampi(y, limit[1], maxi(limit[3] - GameBoard.FIELD_HEIGHT, limit[1])))

# One frame, after the player moved: the camera, then what's solid pushes the
# player out
func step(game: GameState) -> void:
	is_crushed = false
	step_walls(game.enemies)
	if not is_resting():
		shift_camera(game)
	bring_in(game.enemies)
	if has_solid(game.enemies):
		push_player(game.player, game.enemies)

# The same while the world skips a frame (slow motion) but not the player: a
# camera that follows them goes on, and walls still stop them
func follow_player(game: GameState) -> void:
	is_crushed = false
	if is_following:
		shift_camera(game)
	if has_solid(game.enemies):
		push_player(game.player, game.enemies)

# Moves the camera for this frame, and the level with it
func shift_camera(game: GameState) -> void:
	var by := next_camera(game.player) - Vector2i(camera_x, camera_y)
	camera_x += by.x
	camera_y += by.y
	if by != Vector2i.ZERO:
		carry(game, by)

# Test for a camera that doesn't move
func is_resting() -> bool:
	return move_time == 0 and scroll_speed == 0 and not is_following

# Test for a place off the field that the player can walk back to: in the level,
# or this close to it. A level that scrolls leaves behind what it passed
func keeps(x: int, y: int, margin: int) -> bool:
	if not is_following or limit.is_empty():
		return false
	var level_x := x + camera_x
	var level_y := y + camera_y
	return level_x >= limit[0] - margin and level_x <= limit[2] + margin and level_y >= limit[1] - margin and level_y <= limit[3] + margin

# Where the camera is after this frame
func next_camera(player: PlayerState) -> Vector2i:
	if is_following:
		var by_x := mini(player.x_pos - follow_left, 0) + maxi(player.x_pos - (GameBoard.FIELD_WIDTH - follow_left), 0)
		var by_y := mini(player.y_pos - follow_top, 0) + maxi(player.y_pos - (GameBoard.FIELD_HEIGHT - follow_top), 0)
		return limited(camera_x + by_x, camera_y + by_y)
	if scroll_speed != 0:
		var by := Math.velocity(scroll_angle, scroll_speed)
		return limited(camera_x + by.x, camera_y + by.y)
	move_age += 1
	var t := Math.easing(move_age, move_time, move_easing)
	@warning_ignore("integer_division")
	var at := Vector2i(from_x + (to_x - from_x) * t / GameBoard.TRIG_SCALE, from_y + (to_y - from_y) * t / GameBoard.TRIG_SCALE)
	if move_age >= move_time:
		move_time = 0
		at = Vector2i(to_x, to_y)
	return at

# The camera moved: carries what belongs to the level
func carry(game: GameState, by: Vector2i) -> void:
	var w := is_used.find(1)
	while w != -1:
		x1[w] -= by.x
		y1[w] -= by.y
		x2[w] -= by.x
		y2[w] -= by.y
		w = is_used.find(1, w + 1)
	var e := game.enemies.is_used.find(1)
	while e != -1:
		if is_following or game.enemies.is_anchored[e] == 1:
			game.enemies.carry(e, by)
		e = game.enemies.is_used.find(1, e + 1)
	if is_following:
		game.player.x_pos -= by.x
		game.player.y_pos -= by.y
		if game.enemies.player_leader != -1:
			game.enemies.carry(EnemyState.PLAYER_SLOT, by)
		carry_pool(game.bullets, by, ["orbit_cx", "orbit_cy"])
		carry_pool(game.shots, by)
		carry_pool(game.items, by)
		carry_pool(game.lasers, by, ["move_x", "move_y", "points_x", "points_y"])
		carry_pool(game.bullets.fades, by)
		game.enemies.areas.carry(by)
		game.enemies.carry_origins(by)
		game.player.pull_x -= by.x
		game.player.pull_y -= by.y

# Moves every bullet, shot, item or laser. others: more of its arrays with
# places in them (an x one, then a y one)
func carry_pool(pool: Object, by: Vector2i, others := []) -> void:
	var used: PackedByteArray = pool.is_used
	var xs: PackedInt32Array = pool.x_pos
	var ys: PackedInt32Array = pool.y_pos
	var i := used.find(1)
	if i == -1:
		return
	while i != -1:
		xs[i] -= by.x
		ys[i] -= by.y
		i = used.find(1, i + 1)
	pool.x_pos = xs
	pool.y_pos = ys
	for k in others.size():
		var places: PackedInt32Array = pool.get(others[k])
		var amount := by.x if k % 2 == 0 else by.y
		@warning_ignore("integer_division")
		var each := places.size() / used.size()   # a laser has several points
		i = used.find(1)
		while i != -1:
			for n in range(i * each, (i + 1) * each):
				places[n] -= amount
			i = used.find(1, i + 1)
		pool.set(others[k], places)

# ---------------------------------------------------------------------------
# Walls
# ---------------------------------------------------------------------------

# Places a wall between two corners
func place_wall(ax: int, ay: int, bx: int, by: int, p_time: int, p_surface: int, p_bullets: int, p_stops_shots: bool, p_owner: int, p_owner_gen: int) -> void:
	var w := is_used.find(0)
	if w == -1:
		ScriptReport.error("%d walls at most: this one isn't placed" % MAX_WALLS)
		return
	is_used[w] = 1
	x1[w] = mini(ax, bx)
	y1[w] = mini(ay, by)
	x2[w] = maxi(ax, bx)
	y2[w] = maxi(ay, by)
	time[w] = maxi(p_time, 0)
	surface[w] = p_surface
	bullets_do[w] = clampi(p_bullets, 0, Bullets.size() - 1)
	stops_shots[w] = int(p_stops_shots)
	owner[w] = p_owner
	owner_gen[w] = p_owner_gen

# Removes the walls placed by scripts
func clear_walls() -> void:
	is_used.fill(0)

# Counts down the walls, and removes the ones whose enemy is gone
func step_walls(enemies: EnemyManager) -> void:
	var w := is_used.find(1)
	while w != -1:
		if enemies.is_used[owner[w]] == 0 or enemies.generation[owner[w]] != owner_gen[w]:
			is_used[w] = 0
		elif time[w] > 0:
			time[w] -= 1
			if time[w] == 0:
				is_used[w] = 0
		w = is_used.find(1, w + 1)

# Test for anything solid
func has_solid(enemies: EnemyManager) -> bool:
	return map != -1 or is_used.find(1) != -1 or enemies.wall_count > 0

# What's solid around a box, as boxes: [x1 y1 x2 y2, sides it can't push
# toward (the next cell is a wall too: 1 left 2 right 4 top 8 bottom), what it
# does to bullets, stops shots]. A row is SOLID_SIZE ints. but: the one who
# asks, which isn't in its own way
const SOLID_SIZE := 7
func solid_near(ax: int, ay: int, bx: int, by: int, enemies: EnemyManager, but := -1) -> PackedInt32Array:
	var found := PackedInt32Array()
	if map != -1:
		var m := read_map(map)
		for row in range(maxi(Math.floor_div(ay + camera_y, tile), 0), mini(Math.floor_div(by + camera_y, tile), m.rows - 1) + 1):
			for column in range(maxi(Math.floor_div(ax + camera_x, tile), 0), mini(Math.floor_div(bx + camera_x, tile), m.columns - 1) + 1):
				if cell_wall(m, column, row) == 0:
					continue
				var closed := int(cell_wall(m, column - 1, row) != 0) + 2 * int(cell_wall(m, column + 1, row) != 0) \
						+ 4 * int(cell_wall(m, column, row - 1) != 0) + 8 * int(cell_wall(m, column, row + 1) != 0)
				found.append_array([column * tile - camera_x, row * tile - camera_y, (column + 1) * tile - camera_x, (row + 1) * tile - camera_y,
						closed, map_bullets, 1])
	var w := is_used.find(1)
	while w != -1:
		if x1[w] <= bx and x2[w] >= ax and y1[w] <= by and y2[w] >= ay:
			found.append_array([x1[w], y1[w], x2[w], y2[w], 0, bullets_do[w], stops_shots[w]])
		w = is_used.find(1, w + 1)
	if enemies.wall_count > 0:
		var e := enemies.is_used.find(1)
		while e != -1:
			if enemies.wall_width[e] > 0 and enemies.dying[e] == 0 and e != but:
				@warning_ignore("integer_division")
				var half := Vector2i(enemies.wall_width[e] / 2, enemies.wall_height[e] / 2)
				var x := enemies.x_pos[e]
				var y := enemies.y_pos[e]
				if x - half.x <= bx and x + half.x >= ax and y - half.y <= by and y + half.y >= ay:
					found.append_array([x - half.x, y - half.y, x + half.x, y + half.y, 0, Bullets.STOP, 1])
			e = enemies.is_used.find(1, e + 1)
	return found

# Pushes the player out of what's solid, the shortest way. Stuck between two
# walls, or between a wall and the edge of the field: crushed
func push_player(player: PlayerState, enemies: EnemyManager) -> void:
	if not player.is_playing() or player.state == PlayerState.State.DEAD:
		return
	var from := Vector2i(player.x_pos, player.y_pos)
	for turn in 3:
		var found := solid_near(player.x_pos - PLAYER_SIZE, player.y_pos - PLAYER_SIZE, player.x_pos + PLAYER_SIZE, player.y_pos + PLAYER_SIZE, enemies)
		var is_free := true
		for k in range(0, found.size(), SOLID_SIZE):
			var by := way_out(player.x_pos, player.y_pos, PLAYER_SIZE, found, k)
			if by != Vector2i.ZERO:
				is_free = false
				player.x_pos += by.x
				player.y_pos += by.y
		player.stay_in_area()
		if is_free:
			if enemies.player_leader != -1:
				enemies.meet_wall(EnemyState.PLAYER_SLOT, Vector2i(player.x_pos, player.y_pos) - from)
			return
	is_crushed = true

# Half the size of an entity, for the walls: its solid block, or its radius
@warning_ignore("integer_division")
func half_size(enemies: EnemyManager, e: int) -> Vector2i:
	if enemies.wall_width[e] > 0:
		return Vector2i(enemies.wall_width[e] / 2, enemies.wall_height[e] / 2)
	return Vector2i(enemies.radius[e], enemies.radius[e])

# Pushes an entity out of what's solid (hits_walls), the shortest way: it
# bounces, lands or slides (EnemyMovement.meet_wall). Between two walls, it
# stays where the last one put it
func stop_entity(enemies: EnemyManager, e: int) -> void:
	var half := half_size(enemies, e)
	var pushed := Vector2i.ZERO
	for turn in 3:
		var x := enemies.x_pos[e]
		var y := enemies.y_pos[e]
		var found := solid_near(x - half.x, y - half.y, x + half.x, y + half.y, enemies, e)
		var is_free := true
		for k in range(0, found.size(), SOLID_SIZE):
			var by := way_out(enemies.x_pos[e], enemies.y_pos[e], half.x, found, k, half.y)
			if by != Vector2i.ZERO:
				is_free = false
				enemies.x_pos[e] += by.x
				enemies.y_pos[e] += by.y
				pushed += by
		if is_free:
			break
	if pushed != Vector2i.ZERO:
		enemies.meet_wall(e, pushed)

# Test for an entity standing on something
func holds_entity(enemies: EnemyManager, e: int) -> bool:
	if not has_solid(enemies):
		return false
	var half := half_size(enemies, e)
	var x := enemies.x_pos[e]
	var feet := enemies.y_pos[e] + half.y
	return not solid_near(x - half.x + 1, feet, x + half.x - 1, feet, enemies, e).is_empty()

# Test for a player standing on something
func is_on_ground(player: PlayerState, enemies: EnemyManager) -> bool:
	if player.y_pos >= player.area[3]:
		return true
	var feet := player.y_pos + PLAYER_SIZE
	return has_solid(enemies) and not solid_near(player.x_pos - PLAYER_SIZE + 1, feet, player.x_pos + PLAYER_SIZE - 1, feet, enemies).is_empty()

# The shortest way out of a solid box for a square (or a box, with half_y),
# zero if it isn't in it
func way_out(x: int, y: int, half: int, boxes: PackedInt32Array, k: int, half_y := -1) -> Vector2i:
	if half_y == -1:
		half_y = half
	var left := x + half - boxes[k]          # how far to go to leave by each side
	var right := boxes[k + 2] - (x - half)
	var up := y + half_y - boxes[k + 1]
	var down := boxes[k + 3] - (y - half_y)
	if left <= 0 or right <= 0 or up <= 0 or down <= 0:
		return Vector2i.ZERO
	var best := 0x7FFFFFFF
	var out := Vector2i.ZERO
	var closed := boxes[k + 4]
	if closed & 1 == 0 and left < best:
		best = left
		out = Vector2i(-left, 0)
	if closed & 2 == 0 and right < best:
		best = right
		out = Vector2i(right, 0)
	if closed & 4 == 0 and up < best:
		best = up
		out = Vector2i(0, -up)
	if closed & 8 == 0 and down < best:
		best = down
		out = Vector2i(0, down)
	return out

# The shots or bullets of a pool whose center is in something solid. One quick
# look per bullet: solid_near only runs for these
@warning_ignore("integer_division")
func find_inside(pool: Object, enemies: EnemyManager) -> PackedInt32Array:
	var inside := PackedInt32Array()
	var used: PackedByteArray = pool.is_used
	var i := used.find(1)
	if i == -1:
		return inside
	var xs: PackedInt32Array = pool.x_pos
	var ys: PackedInt32Array = pool.y_pos
	var cells := PackedByteArray()
	var columns := 0
	var rows := 0
	if map != -1:
		var m := read_map(map)
		cells = m.cells
		columns = m.columns
		rows = m.rows
	var boxes := PackedInt32Array()
	var w := is_used.find(1)
	while w != -1:
		boxes.append_array([x1[w], y1[w], x2[w], y2[w]])
		w = is_used.find(1, w + 1)
	if enemies.wall_count > 0:
		for e in GameBoard.MAX_ENEMIES:
			if enemies.is_used[e] == 1 and enemies.wall_width[e] > 0 and enemies.dying[e] == 0:
				var half_x := enemies.wall_width[e] / 2
				var half_y := enemies.wall_height[e] / 2
				boxes.append_array([enemies.x_pos[e] - half_x, enemies.y_pos[e] - half_y, enemies.x_pos[e] + half_x, enemies.y_pos[e] + half_y])
	var box_count := boxes.size()
	while i != -1:
		var x := xs[i]
		var y := ys[i]
		var is_in := false
		if columns > 0 and x > -SOFT_MARGIN and y > -SOFT_MARGIN and x < GameBoard.FIELD_WIDTH + SOFT_MARGIN and y < GameBoard.FIELD_HEIGHT + SOFT_MARGIN:
			var level_x := x + camera_x
			var level_y := y + camera_y
			if level_x >= 0 and level_y >= 0:
				var column := level_x / tile
				var row := level_y / tile
				if column < columns and row < rows:
					var letter := cells[row * columns + column]
					is_in = letter != 0 and letter_wall[letter - 1] != NO_WALL
		var k := 0
		while k < box_count and not is_in:
			is_in = x >= boxes[k] and x <= boxes[k + 2] and y >= boxes[k + 1] and y <= boxes[k + 3]
			k += 4
		if is_in:
			inside.append(i)
		i = used.find(1, i + 1)
	return inside

# How far a beam from x y goes before something that stops shots: reach at most
@warning_ignore("integer_division")
func beam_reach(x: int, y: int, angle: int, reach: int, enemies: EnemyManager) -> int:
	var way := Vector2i(Math.icos(angle), Math.isin(angle))
	var end := Vector2i(x + way.x * reach / GameBoard.TRIG_SCALE, y + way.y * reach / GameBoard.TRIG_SCALE)
	var found := solid_near(mini(x, end.x), mini(y, end.y), maxi(x, end.x), maxi(y, end.y), enemies)
	for k in range(0, found.size(), SOLID_SIZE):
		if found[k + 6] == 0:
			continue
		# Where it enters and leaves the box, on each axis
		var enters := 0
		var leaves := reach
		for axis in 2:
			var low: int = found[k + axis] - [x, y][axis]
			var high: int = found[k + 2 + axis] - [x, y][axis]
			if way[axis] == 0:
				if low > 0 or high < 0:
					leaves = -1
				continue
			var a: int = low * GameBoard.TRIG_SCALE / way[axis]
			var b: int = high * GameBoard.TRIG_SCALE / way[axis]
			enters = maxi(enters, mini(a, b))
			leaves = mini(leaves, maxi(a, b))
		if enters <= leaves:
			reach = enters
	return reach

# After they moved: the shots and the bullets against what's solid (beams: beam_reach)
func stop_shots(shots: PlayerShots, enemies: EnemyManager) -> void:
	for i in find_inside(shots, enemies):
		if shots.from_bomb[i] == 1 or shots.beam[i] > 0:
			continue
		var found := solid_near(shots.x_pos[i], shots.y_pos[i], shots.x_pos[i], shots.y_pos[i], enemies)
		for k in range(0, found.size(), SOLID_SIZE):
			if found[k + 6] == 1:
				shots.is_used[i] = 0
				break

func stop_bullets(bullets: BulletManager, enemies: EnemyManager) -> void:
	for i in find_inside(bullets, enemies):
		var x := bullets.x_pos[i]
		var y := bullets.y_pos[i]
		var found := solid_near(x, y, x, y, enemies)
		for k in range(0, found.size(), SOLID_SIZE):
			if found[k + 5] == Bullets.PASS:
				continue
			if found[k + 5] == Bullets.BOUNCE:
				bounce(bullets, i, way_out(x, y, 1, found, k))
			else:
				bullets.fades.add(bullets, i, BulletFades.DESPAWN_FAST)
				bullets.is_used[i] = 0
			break

# A bullet bounces on a wall, out by `by`
func bounce(bullets: BulletManager, i: int, by: Vector2i) -> void:
	bullets.x_pos[i] += by.x
	bullets.y_pos[i] += by.y
	if by.x != 0 and (bullets.dx[i] < 0) != (by.x < 0):
		@warning_ignore("integer_division")
		bullets.angle[i] = (GameBoard.ANGLE_UNIT / 2 - bullets.angle[i]) & GameBoard.ANGLE_MASK
		bullets.gvx[i] = -bullets.gvx[i]
	elif by.y != 0 and (bullets.dy[i] < 0) != (by.y < 0):
		bullets.angle[i] = -bullets.angle[i] & GameBoard.ANGLE_MASK
		bullets.gvy[i] = -bullets.gvy[i]
	else:
		return
	bullets.calc_velocity(i)
