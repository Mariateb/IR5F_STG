extends RefCounted
class_name SmoothMotion

# ---------------------------------------------------------------------------
# Slow motion that looks smooth: the world only moves on some of the frames
# (GameSpeed), so in between, what moves is drawn part of the way from where it
# was to where it is. It's up to one frame late, which can't be seen.
#
#   motion.follow()          after each frame of the game
#   motion.draw(callable)    runs drawing code with the places in between
#
# The drawing code reads the game's arrays as usual: draw() lends it others,
# and puts the real ones back right after. The game never sees them. At normal
# speed, nothing of this happens.
# ---------------------------------------------------------------------------

const FARTHEST_STEP := 64 * GameBoard.UNIT   # further than this in a frame: it didn't move, it's somewhere (or someone) else

var game: GameState
var is_on := false
var last := {}      # the pools, as they were after the last frame
var before := {}    # and before the world last moved
var lent := []      # [object, name of a variable, what to draw]
var kept := []      # the real values, while the others are lent

func _init(p_game: GameState) -> void:
	game = p_game

# After each frame of the game
func follow() -> void:
	is_on = false
	lent.clear()
	if game.speed.is_normal():
		last.clear()
		before.clear()
		return
	if not game.speed.is_between:
		before = last
	last = copy_places()
	if before.is_empty():
		return
	is_on = true
	var back := GameSpeed.NORMAL - game.speed.share   # how far back from where it is, in 256ths
	# With a camera that follows the player, everything moves the other way
	var camera := Vector2i.ZERO
	if game.enemies.terrain.is_following:
		camera = Vector2i(last.camera) - Vector2i(before.camera)
	var pools := [game.bullets, game.enemies, game.lasers]
	if not game.speed.spares_player:
		pools.append_array([game.shots, game.items])
		var player := game.player
		lend(player, "x_pos", between(before.player.x, player.x_pos, camera.x, back))
		lend(player, "y_pos", between(before.player.y, player.y_pos, camera.y, back))
	for pool: Object in pools:
		move_pool(pool, camera, back)
	move_lasers(camera, back)

# A place part of the way back to where it was
@warning_ignore("integer_division")
static func between(was: int, now: int, camera: int, back: int) -> int:
	var by := now - was + camera
	return now if absi(by) > FARTHEST_STEP else now - by * back / GameSpeed.NORMAL

# What's needed to draw in between next time
func copy_places() -> Dictionary:
	var places := { "camera": Vector2i(game.enemies.terrain.camera_x, game.enemies.terrain.camera_y), "player": Vector2i(game.player.x_pos, game.player.y_pos) }
	for pool: Object in [game.bullets, game.enemies, game.lasers, game.shots, game.items]:
		places[pool] = { "is_used": pool.is_used.duplicate(), "x_pos": pool.x_pos.duplicate(), "y_pos": pool.y_pos.duplicate(),
				"generation": pool.generation.duplicate() if "generation" in pool else PackedInt32Array() }
	if game.lasers.is_used.find(1) != -1:
		for name in ["angle", "travelled", "points_x", "points_y", "point_head", "point_count"]:
			places[game.lasers][name] = game.lasers.get(name).duplicate()
	return places

func lend(object: Object, name: String, value: Variant) -> void:
	lent.append([object, name, value])

# Bullets, enemies, shots, items, and the heads of the lasers
@warning_ignore("integer_division")
func move_pool(pool: Object, camera: Vector2i, back: int) -> void:
	var is_used: PackedByteArray = pool.is_used
	var i := is_used.find(1)
	if i == -1:
		return
	var was: Dictionary = before[pool]
	var was_used: PackedByteArray = was.is_used
	var was_x: PackedInt32Array = was.x_pos
	var was_y: PackedInt32Array = was.y_pos
	var was_generation: PackedInt32Array = was.generation
	var generation: PackedInt32Array = pool.generation if not was_generation.is_empty() else was_generation
	var has_generation := not generation.is_empty()
	var x: PackedInt32Array = pool.x_pos.duplicate()
	var y: PackedInt32Array = pool.y_pos.duplicate()
	while i != -1:
		if was_used[i] == 1 and (not has_generation or was_generation[i] == generation[i]):
			var by_x := x[i] - was_x[i] + camera.x
			var by_y := y[i] - was_y[i] + camera.y
			if absi(by_x) <= FARTHEST_STEP and absi(by_y) <= FARTHEST_STEP:
				x[i] -= by_x * back / GameSpeed.NORMAL
				y[i] -= by_y * back / GameSpeed.NORMAL
		i = is_used.find(1, i + 1)
	lend(pool, "x_pos", x)
	lend(pool, "y_pos", y)

# The rest of the lasers: beams that turn, tails, and the bodies of the curvy
# ones, which slide along themselves. (Folded ones move on whole frames)
@warning_ignore("integer_division")
func move_lasers(camera: Vector2i, back: int) -> void:
	var l := game.lasers
	var was: Dictionary = before[l]
	if l.is_used.find(1) == -1 or not was.has("angle"):
		return
	var angle := l.angle.duplicate()
	var travelled := l.travelled.duplicate()
	var points_x := l.points_x.duplicate()
	var points_y := l.points_y.duplicate()
	var size := LaserState.MAX_POINTS
	var i := l.is_used.find(1)
	while i != -1:
		if was.is_used[i] == 1 and was.generation[i] == l.generation[i]:
			var turned := posmod(angle[i] - was.angle[i] + GameBoard.ANGLE_UNIT / 2, GameBoard.ANGLE_UNIT) - GameBoard.ANGLE_UNIT / 2
			angle[i] = (angle[i] - turned * back / GameSpeed.NORMAL) & GameBoard.ANGLE_MASK
			travelled[i] -= (travelled[i] - was.travelled[i]) * back / GameSpeed.NORMAL
			if l.kind[i] == LaserState.Kind.CURVE:
				for k in mini(l.point_count[i], was.point_count[i]):
					var here := i * size + (l.point_head[i] - k + size) % size
					var there: int = i * size + (was.point_head[i] - k + size) % size
					points_x[here] = between(was.points_x[there], l.points_x[here], camera.x, back)
					points_y[here] = between(was.points_y[there], l.points_y[here], camera.y, back)
		i = l.is_used.find(1, i + 1)
	lend(l, "angle", angle)
	lend(l, "travelled", travelled)
	lend(l, "points_x", points_x)
	lend(l, "points_y", points_y)

# Runs drawing code with everything in between
func draw(code: Callable) -> void:
	if not is_on or not kept.is_empty():
		code.call()
		return
	for change: Array in lent:
		kept.append(change[0].get(change[1]))
		change[0].set(change[1], change[2])
	code.call()
	for k in lent.size():
		lent[k][0].set(lent[k][1], kept[k])
	kept.clear()
