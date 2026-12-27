extends "res://tests/test_group.gd"
# Random scenes (test "random"): bullets and lasers of every kind and orders of
# every kind, drawn from a seed. BulletCore (C++) and GDScript play the same
# scene, and everything about the bullets, the lasers and the player is compared
# every frame.
#
#   --seeds 5000        more scenes than usual
#   --first-seed 1234   from this one: with --seeds 1, one scene again
#
# There's no script here: a scene acts on the pools directly, so it reaches
# what no card does (a slot used again on the frame it was freed, a full pool).

const Steps := ECLNames.Steps
const PX := GameBoard.UNIT
const SEEDS := 60             # without --seeds (about 25 s). Before a release: --seeds 5000
const FRAMES := 90
const FULL_EVERY := 40        # one scene in 40 has almost no free slot...
const FULL_FRAMES := 12       # ...and is shorter: it's slow in GDScript
const REPEAT_EVERY := 10      # one scene in 10 is played a second time by C++
const WILD_EVERY := 5         # one scene in 5 also has absurd numbers: a script can compute any
const WILD := [-2147483648, 2147483647, -1000000000, 1000000000, -10000000, 10000000, -300000, 300000]
const PATHS := 3
const SETUPS := 6             # different bullets in a scene

# A scene being played: a game, and the random numbers that drive it
class Scene:
	var game := GameState.new(1)
	var rng := RandomNumberGenerator.new()
	var setups := PackedInt32Array()   # SETUPS rows, one after another
	var length := FRAMES
	var is_wild := false

	func _init(p_seed: int, core: bool) -> void:
		rng.seed = p_seed
		is_wild = p_seed % WILD_EVERY == 0
		game.bullets.use_core = core
		game.lasers.use_core = core
		for k in 2:
			game.enemies.spawn(place(), 1000, 0, 16 * PX, 0)
		for k in PATHS * BulletState.PATH_SIZE:
			game.bullets.paths.append(0 if k % BulletState.PATH_SIZE < 2 else number(-200 * PX, 200 * PX))
		for k in SETUPS:
			setups.append_array(make_setup())
		if p_seed % FULL_EVERY == 0:
			length = FULL_FRAMES
			fill_pool()

	# A number in a range. Often one of its ends, 0 or a round one: that's what
	# lands exactly on an edge, where mistakes are
	func number(low: int, high: int) -> int:
		if is_wild and rng.randi() % 25 == 0:
			return WILD[rng.randi() % WILD.size()]
		return choice(low, high)

	# The same for what can only be in its range: a type, a group, a count
	func choice(low: int, high: int) -> int:
		match rng.randi() % 12:
			0: return low
			1: return high
			2: return clampi(0, low, high)
			3, 4, 5: return clampi(snappedi(rng.randi_range(low, high), 64), low, high)
		return rng.randi_range(low, high)

	func chance(percent: int) -> bool:
		return rng.randi() % 100 < percent

	func place() -> Vector2i:
		if chance(20):   # exactly on the edge, or in a corner
			return Vector2i([0, 192 * PX, GameBoard.FIELD_WIDTH][rng.randi() % 3], [0, 224 * PX, GameBoard.FIELD_HEIGHT][rng.randi() % 3])
		return Vector2i(number(-40 * PX, GameBoard.FIELD_WIDTH + 40 * PX), number(-40 * PX, GameBoard.FIELD_HEIGHT + 40 * PX))

	func group() -> int:
		return choice(-1, 3)   # few groups, so the orders find someone

	# The values of a step: [kind, frames, a, b]
	func make_step() -> PackedInt32Array:
		var kind := rng.randi() % Steps.size()
		var frames := choice(-1, 30)
		match kind:
			Steps.ACCEL: return [kind, frames, number(-80, 80), 0]
			Steps.CURVE: return [kind, frames, number(-300, 300), 0]
			Steps.SPEED: return [kind, frames, number(-100, 8 * PX), 0]
			Steps.TURN, Steps.ANGLE: return [kind, frames, number(-9000, 9000), 0]
			Steps.AIM: return [kind, frames, number(-5, 6 * PX), 0]
			Steps.LOOK: return [kind, frames, choice(-1, ECLNames.BulletTypes.size()), choice(0, 9)]
			Steps.EMIT: return [kind, frames, number(-1, 12), number(-9, 9)]
			Steps.POP: return [kind, frames, number(-9, 9), 0]
			Steps.HOME: return [kind, frames, number(-30, 300), 0]
			Steps.SIZE: return [kind, frames, number(-10, 1500), 0]
			Steps.FADE: return [kind, frames, number(-10, 300), 0]
			Steps.GHOST: return [kind, frames, choice(0, 1), 0]
			Steps.FOLLOW: return [kind, maxi(frames, 1), choice(0, PATHS - 1), 1 if chance(50) else -1]
		return [kind, frames, 0, 0]

	# A bullet setup: a normal bullet, and a few of the things it can have
	func make_setup() -> PackedInt32Array:
		var cfg := BulletState.DEFAULT_CFG.duplicate()
		cfg[BulletState.CFG_TYPE] = choice(0, ECLNames.BulletTypes.size() - 1)
		cfg[BulletState.CFG_COLOR] = choice(0, 9)
		cfg[BulletState.CFG_ROT_MODE] = choice(0, 4)
		cfg[BulletState.CFG_ROT_VALUE] = number(-600, 600)
		cfg[BulletState.CFG_GROUP] = choice(0, 3)
		if chance(15):
			cfg[BulletState.CFG_RADIUS] = number(-1, 30 * PX)
		if chance(30):
			cfg[BulletState.CFG_SCALE] = number(0, 2000)
			cfg[BulletState.CFG_SCALE_TARGET] = number(0, 2000)
			cfg[BulletState.CFG_SCALE_FRAMES] = number(0, 40)
		if chance(20):
			cfg[BulletState.CFG_ALPHA] = number(0, 255)
			cfg[BulletState.CFG_ALPHA_TARGET] = number(0, 255)
			cfg[BulletState.CFG_ALPHA_FRAMES] = number(0, 40)
		if chance(20):
			cfg[BulletState.CFG_OFFSET] = number(-60 * PX, 60 * PX)
		if chance(20):
			cfg[BulletState.CFG_DELAY] = number(0, 20)
		if chance(25):
			cfg[BulletState.CFG_ACCEL] = number(-100, 100)
			cfg[BulletState.CFG_ACCEL_FRAMES] = number(-1, 40)
		if chance(25):
			cfg[BulletState.CFG_TURN] = number(-300, 300)
			cfg[BulletState.CFG_TURN_FRAMES] = number(-1, 40)
		if chance(25):
			cfg[BulletState.CFG_GRAVITY] = number(-9000, 9000)
			cfg[BulletState.CFG_GRAVITY_ANGLE] = number(0, 4095)
		if chance(35):
			cfg[BulletState.CFG_WALL_MODE] = choice(0, BulletState.WallMode.size() - 1)
			cfg[BulletState.CFG_WALLS] = choice(0, 15)
			cfg[BulletState.CFG_WALL_COUNT] = number(0, 5)
		if chance(60):
			cfg[BulletState.CFG_EVENT] = choice(0, 9)
		if chance(25):
			cfg[BulletState.CFG_ORBIT_MODE] = choice(0, BulletState.OrbitMode.size() - 1)
			cfg[BulletState.CFG_ORBIT_SPIN] = number(-200, 200)
		if chance(30):
			cfg[BulletState.CFG_REACT_KIND] = choice(0, ECLNames.Reactions.size())
			cfg[BulletState.CFG_REACT_TARGET] = choice(0, 1)
			cfg[BulletState.CFG_REACT_GROUP] = group()
			cfg[BulletState.CFG_REACT_VALUE] = number(-9, 9)
		if chance(50):
			var count := choice(1, 5) if chance(90) else BulletState.MAX_STEPS
			cfg[BulletState.CFG_STEP_COUNT] = count
			for s in count:
				var step := make_step()
				for k in BulletState.STEP_SIZE:
					cfg[BulletState.CFG_STEPS + s * BulletState.STEP_SIZE + k] = step[k]
		if chance(20):
			cfg[BulletState.CFG_SPAWN] = number(0, 20) if chance(50) else Ghosts.GHOST
		if chance(20):
			cfg[BulletState.CFG_BOUNCE_EVENT] = choice(0, 9)
		if chance(10):
			cfg[BulletState.CFG_NEAR] = number(0, 60 * PX)
		if chance(20):
			cfg[BulletState.CFG_VALUES] = 1
			for k in BulletState.VALUE_COUNT:
				cfg[BulletState.CFG_VALUES + 1 + k] = number(-999, 999)
		if chance(10):
			cfg[BulletState.CFG_TRAIL] = choice(1, 9)
			cfg[BulletState.CFG_TRAIL_EVERY] = choice(1, 10)
			cfg[BulletState.CFG_TRAIL_ANGLE] = number(-2048, 2048)
			cfg[BulletState.CFG_TRAIL_SPEED] = number(0, 2 * PX)
		if chance(20):
			cfg[BulletState.CFG_HP] = number(0, 20)
			cfg[BulletState.CFG_DEATH_EVENT] = choice(0, 9)
		if chance(10):
			cfg[BulletState.CFG_TOUCH_GROUPS] = choice(0, 15)
			cfg[BulletState.CFG_TOUCH_EVENT] = choice(1, 9)
		return cfg

	# Leaves a few free slots only
	func fill_pool() -> void:
		var count := GameBoard.MAX_BULLETS - choice(1, 60)
		var angles := PackedInt32Array()
		var speeds := PackedInt32Array()
		for k in count:
			angles.append(k * 37 % 4096)
			speeds.append(k % 700)
		game.bullets.spawn_many(Vector2i(192 * PX, 224 * PX), angles, speeds)

	# An enemy that fires, and its generation. Sometimes nobody
	func owner() -> Vector2i:
		var o := choice(-1, 1)
		return Vector2i(o, game.enemies.generation[o] if o != -1 else 0)

	# The n-th thing in use of a pool, -1 if it's empty
	func anyone(is_used: PackedByteArray) -> int:
		var count := is_used.count(1)
		if count == 0:
			return -1
		var slot := -1
		for k in rng.randi() % mini(count, 50) + 1:
			slot = is_used.find(1, slot + 1)
		return slot

	# --- One frame -------------------------------------------------------

	func play() -> void:
		var player := game.player
		if chance(30):
			player.x_pos = choice(0, GameBoard.FIELD_WIDTH)
			player.y_pos = choice(0, GameBoard.FIELD_HEIGHT)
		for e in 2:
			game.enemies.x_pos[e] = clampi(game.enemies.x_pos[e] + choice(-3 * PX, 3 * PX), 0, GameBoard.FIELD_WIDTH)
		if chance(5):   # another enemy takes the place of this one
			var e := rng.randi() % 2
			game.enemies.is_used[e] = int(chance(80))
			game.enemies.generation[e] += 1
		answer_events()
		for k in rng.randi() % 4:
			give_order()
		if chance(25):
			game.bullets.apply_areas(make_areas())
		game.bullets.step()
		game.bullets.find_touches()
		game.lasers.step()
		game.bullets.fades.step()

	# Does the player get hit? Grazes on the way
	func is_hit() -> bool:
		var p := game.player
		if game.bullets.core_pools():
			var found := game.rules.core_check(game.lasers)
			return found.y != 0 or found.z != 0
		return game.rules.graze_and_hit_gd() or game.lasers.hits(p.x_pos, p.y_pos, p.hitbox_radius)

	# The events of the last frame: some fire a bullet from there, as the
	# scripts do. The slot of a bullet that burst is free: often this one takes it
	func answer_events() -> void:
		var b := game.bullets
		var queue := b.events + game.lasers.events
		b.events = PackedInt32Array()
		b.event_values = PackedInt32Array()
		game.lasers.events = PackedInt32Array()
		for base in range(0, mini(queue.size(), 12 * BulletState.EVENT_SIZE), BulletState.EVENT_SIZE):
			if chance(50):
				b.spawn(Vector2i(queue[base + BulletState.EV_X], queue[base + BulletState.EV_Y]), queue[base + BulletState.EV_ANGLE] + number(-500, 500), number(0, 3 * PX),
						setups, a_setup(), queue[base + BulletState.EV_OWNER], queue[base + BulletState.EV_GEN], queue[base + BulletState.EV_BULLET], queue[base + BulletState.EV_BULLET_GEN])

	# Where a setup starts in setups
	func a_setup() -> int:
		return rng.randi() % SETUPS * BulletState.CFG_SIZE

	func make_areas() -> PackedInt32Array:
		var rows := PackedInt32Array()
		for k in rng.randi() % 4 + 1:
			var at := place()
			rows.append_array([choice(BulletAreas.Kind.ATTRACT, BulletAreas.Kind.ZONE), at.x, at.y, number(0, 150 * PX),
					number(0, 400 * PX), number(0, 400 * PX), group(), number(-200, 200), number(0, 600), choice(-1, 9), int(chance(15))])
		return rows

	func give_order() -> void:
		var b := game.bullets
		var l := game.lasers
		var from := owner()
		var step := make_step()
		match rng.randi() % 22:
			0, 1, 2, 3, 4, 5:   # a volley, small (GDScript in both) or big (C++)
				var angles := PackedInt32Array()
				var speeds := PackedInt32Array()
				for k in choice(1, 40):
					angles.append(number(-5000, 5000))
					speeds.append(number(0, 5 * PX))
				var source := anyone(b.is_used)
				b.spawn_many(place(), angles, speeds, setups, a_setup(), from.x, from.y, source, b.generation[source] if source != -1 else 0)
			6, 7:
				l.spawn_fixed(place(), number(0, 4095), number(0, 500 * PX), number(0, 40 * PX), number(0, 30), number(0, 40), number(-40, 40),
						setups, a_setup(), from.x, from.y, chance(50), number(0, 12), number(0, 12))
			8, 9:
				l.spawn_shot(place(), number(0, 4095), number(0, 8 * PX), number(0, 200 * PX), number(0, 20 * PX), setups, a_setup(), from.x, from.y)
			10, 11:
				l.spawn_curve(place(), number(0, 4095), number(0, 6 * PX), number(0, 60), number(-80, 80), number(0, 20 * PX), setups, a_setup(), from.x, from.y)
			12: b.group_clear(group())
			13: b.group_cancel(group(), number(0, 32))
			14: b.group_freeze(group(), number(-1, 20))
			15, 16:
				if step[0] != Steps.FOLLOW:   # only in a setup
					b.group_step(group(), step[0], step[1], step[2], step[3])
			17:
				if step[0] != Steps.FOLLOW:
					l.group_step(group(), step[0], step[1], step[2], step[3])
			18:
				if chance(50):
					l.group_clear(group())
				else:
					l.group_freeze(group(), number(-1, 20))
			19: order_laser(anyone(l.is_used))
			20:
				var i := anyone(b.is_used)
				if i != -1:
					b.remove(i, number(0, 32))
			21:
				for i in b.list_shootable():
					b.damage_bullet(i, number(0, 20))

	func order_laser(i: int) -> void:
		if i == -1:
			return
		match rng.randi() % 4:
			0: game.lasers.turn_laser(i, number(-9000, 9000), number(0, 20))
			1: game.lasers.turn_laser_to(i, number(0, 4095), number(0, 20))
			2:
				var at := place()
				game.lasers.move_laser(i, at.x, at.y, number(0, 20))
			3: game.lasers.end_laser(i)

# ---------------------------------------------------------------------------

# C++ and GDScript give the same game, whatever happens in it
func test_random(_cards: PackedStringArray) -> void:
	if not BulletManager.HAS_CORE:
		print("  skipped: BulletCore not loaded")
		return
	var first: int = runner.number_after("--first-seed", 1)
	var count: int = runner.number_after("--seeds", frames(SEEDS))
	var most := [0, 0]
	var wrong := 0
	for s in range(first, first + count):
		var problem := compare(s, most)
		if problem != "":
			fail("random: seed %d: %s" % [s, problem])
			wrong += 1
			if wrong == 10:
				print("  stopped at 10 wrong seeds")
				return
	if wrong == 0:
		print("  ok %d scenes from seed %d, up to %d bullets and %d lasers at once" % [count, first, most[0], most[1]])

# Plays a scene in both versions. What's wrong, "" for nothing
func compare(s: int, most: Array) -> String:
	var a := Scene.new(s, true)
	var b := Scene.new(s, false)
	for f in a.length:
		a.play()
		b.play()
		var hits := [a.is_hit(), b.is_hit()]
		if hits[0] != hits[1]:
			return "the player is hit in %s only, at frame %d" % ["C++" if hits[0] else "GDScript", f + 1]
		var difference := find_difference(a.game, b.game)
		if difference != "":
			return "C++ and GDScript differ at frame %d: %s" % [f + 1, difference]
		most[0] = maxi(most[0], a.game.bullets.is_used.count(1))
		most[1] = maxi(most[1], a.game.lasers.is_used.count(1))
	if s % REPEAT_EVERY == 0:
		var again := Scene.new(s, true)
		for f in again.length:
			again.play()
			again.is_hit()
		var difference := find_difference(a.game, again.game)
		if difference != "":
			return "played twice, it isn't the same game: " + difference
	return ""

# The first variable that isn't the same in two games, "" if there's none
func find_difference(a: GameState, b: GameState) -> String:
	var parts := { "bullets": [a.bullets, b.bullets], "fades": [a.bullets.fades, b.bullets.fades], "lasers": [a.lasers, b.lasers],
			"rules": [a.rules, b.rules], "player": [a.player, b.player] }
	for part in parts:
		for name in names_of(parts[part][0]):
			var x: Variant = parts[part][0].get(name)
			var y: Variant = parts[part][1].get(name)
			if x == y:
				continue
			if x is PackedInt32Array or x is PackedByteArray:
				if x.size() != y.size():
					return "%s.%s has %d values and %d" % [part, name, x.size(), y.size()]
				for k in x.size():
					if x[k] != y[k]:
						return "%s.%s[%d] is %d and %d" % [part, name, k, x[k], y[k]]
			return "%s.%s is %s and %s" % [part, name, x, y]
	return ""

# The state variables of a part (looked up once: it's slow)
var names := {}
func names_of(part: Object) -> Array[String]:
	var script: Script = part.get_script()
	if not names.has(script):
		names[script] = GameState.state_names(part)
	return names[script]
