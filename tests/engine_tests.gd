extends "res://tests/test_group.gd"
# The engine on every card and stage: C++ against GDScript, golden files, snapshots, limits.

const GOLDEN_DIR := "res://tests/golden"
const GOLDEN_FRAMES := 1200
const CORE_SOURCE := "res://bullet_core/src/bullet_core.cpp"

# Every card compiles
func test_compile(cards: PackedStringArray) -> void:
	for c in cards:
		if ECLParser.load_ecl(cards_dir + "/" + c) == -1:
			fail("compile: %s has errors (see above)" % c)
		else:
			print("  ok ", c)
	# The shot types of every character
	for choice in Character.list_choices():
		var c := Character.load_id(choice[0], choice[1])
		if c.shot_script.source.files[0].begins_with("(") or c.bomb_script.source.files[0].begins_with("("):
			fail("compile: %s's shot type %d has errors (see above)" % choice)
		else:
			print("  ok %s: %s" % [c.name, c.shot_type])

# Records the golden hashes
func update_golden(cards: PackedStringArray) -> void:
	print("--- recording golden hashes (%d frames per card)" % GOLDEN_FRAMES)
	DirAccess.make_dir_recursive_absolute(GOLDEN_DIR)
	for c in cards:
		var game = Scenario.create(cards_dir + "/" + c)
		if game == null:
			fail("golden: %s does not compile" % c)
			continue
		var lines := PackedStringArray()
		for f in GOLDEN_FRAMES:
			game.play()
			lines.append(str(game.state_hash()))
		var file := FileAccess.open(GOLDEN_DIR + "/" + c, FileAccess.WRITE)
		file.store_string("\n".join(lines) + "\n")
		print("  recorded ", c)

# Hashes match the golden files
func test_golden(cards: PackedStringArray) -> void:
	for c in cards:
		var path := GOLDEN_DIR + "/" + c
		if not FileAccess.file_exists(path):
			fail("golden: %s has no golden file (record it with --update-golden)" % c)
			continue
		var expected := FileAccess.get_file_as_string(path).split("\n", false)
		var game = Scenario.create(cards_dir + "/" + c)
		if game == null:
			fail("golden: %s does not compile" % c)
			continue
		var count := mini(frames(GOLDEN_FRAMES), expected.size())
		var ok := true
		for f in count:
			game.play()
			if str(game.state_hash()) != expected[f]:
				fail("golden: %s differs from the recorded game at frame %d" % [c, f + 1])
				ok = false
				break
		if ok:
			print("  ok %s (%d frames)" % [c, count])

# C++ and GDScript give the same game
func test_core(cards: PackedStringArray) -> void:
	if not BulletManager.HAS_CORE:
		print("  skipped: BulletCore not loaded")
		return
	# The library is the one of the source: built again, and committed with it
	var written := RegEx.create_from_string("\\bCORE_VERSION\\s*=\\s*(\\d+);").search(FileAccess.get_file_as_string(CORE_SOURCE))
	if written == null or written.get_string(1).to_int() != BulletManager.CORE_VERSION:
		fail("core: BulletCore is version %d, its source is %s: build it again" % [BulletManager.CORE_VERSION, written.get_string(1) if written != null else "?"])
	for c in cards:
		var a = Scenario.create(cards_dir + "/" + c, true)
		var b = Scenario.create(cards_dir + "/" + c, false)
		if a == null:
			continue
		var ok := true
		for f in frames(900):
			a.play()
			b.play()
			if a.state_hash() != b.state_hash():
				fail("core: %s: C++ and GDScript differ at frame %d" % [c, f + 1])
				ok = false
				break
		if ok:
			print("  ok ", c)

# heavy: the cards made to be too much, played in C++ up to a loaded moment (pools
# full, hundreds of mirrors and lasers, bullets touching), then from there in
# both: GDScript would take minutes to get there by itself
const HEAVY := {   # card: the frames to compare from
	"res://tests/cards/stress_test_2.ir5f": [640, 2100],
	"res://tests/cards/many_touches.ir5f": [60, 200],
}
const HEAVY_FRAMES := 25

# C++ and GDScript do the same with the pools full
func test_heavy(_cards: PackedStringArray) -> void:
	if not BulletManager.HAS_CORE:
		print("  skipped: BulletCore not loaded")
		return
	for card in HEAVY:
		var a: GameState = Scenario.create(card, true)
		var b: GameState = Scenario.create(card, false)
		if a == null or b == null:
			fail("heavy: %s does not compile" % card)
			continue
		for from in HEAVY[card]:
			while a.frame < from:
				a.play()
			b.restore(a.snapshot())
			for f in HEAVY_FRAMES:
				a.play()
				b.play()
				if a.state_hash() != b.state_hash():
					fail("heavy: %s: C++ and GDScript differ at frame %d" % [card.get_file(), a.frame])
					break
			print("  ok %s from frame %d: %d bullets, %d lasers" % [card.get_file(), from, a.bullets.is_used.count(1), a.lasers.is_used.count(1)])

# C++ and GDScript give the same player's shots: random ones with everything a
# shot can do, on random enemies, whole state every frame
const SHOT_GAMES := 12
const SHOT_FRAMES := 150

func test_shots(_cards: PackedStringArray) -> void:
	if not BulletManager.HAS_CORE or BulletManager.CORE_VERSION < BulletManager.CORE_SHOTS:
		print("  skipped: BulletCore has no shots")
		return
	var seen := {}
	for n in SHOT_GAMES:
		var random := RandomNumberGenerator.new()
		random.seed = n + 1
		var games: Array[GameState] = [Scenario.new(1), Scenario.new(1)]
		games[1].bullets.use_core = false
		for f in SHOT_FRAMES:
			if f % 10 == 0:
				var enemy := [random.randi_range(-20, 400) * 256, random.randi_range(-20, 300) * 256, random.randi_range(1, 400), random.randi_range(1, 40) * 256]
				var role := random.randi_range(0, 1)
				for game in games:
					var e := game.enemies.spawn(Vector2i(enemy[0], enemy[1]), enemy[2], 0, enemy[3], 0, false)
					if e != -1:
						game.enemies.role[e] = role
			for k in 3:
				var shot := random_shot(random)
				for game in games:
					var slot := game.shots.is_used.find(0)
					game.shots.is_used[slot] = 1
					for name: String in shot:
						game.shots.get(name)[slot] = shot[name]
			var dealt := []
			for game in games:
				game.player.option_x[0] = f * 256
				dealt.append(game.shots.step(game.enemies, game.player))
				game.enemies.step()
			var a := games[0]
			var b := games[1]
			for name in ["hits", "bursts", "explosions", "beams"]:
				var happened: bool = dealt[0] > 0 if name == "hits" else a.shots.beam.count(0) < PlayerShots.MAX_SHOTS if name == "beams" else not a.shots.get(name).is_empty()
				seen[name] = seen.get(name, 0) + int(happened)
			if dealt[0] != dealt[1] or a.shots.bursts != b.shots.bursts or a.shots.explosions != b.shots.explosions or a.state_hash() != b.state_hash():
				fail("shots: game %d: C++ and GDScript differ at frame %d" % [n, f])
				return
	for name in ["hits", "bursts", "explosions", "beams"]:
		if seen[name] < 20:
			fail("shots: only %d frames with %s: the test doesn't check them" % [seen[name], name])
	print("  ok ", seen)

# The settings of a shot, any of them (PlayerShots.PER_SHOT)
func random_shot(random: RandomNumberGenerator) -> Dictionary:
	var some := func(chance: float, least: int, most: int, otherwise := 0) -> int:
		return random.randi_range(least, most) if random.randf() < chance else otherwise
	return {
		"x_pos": random.randi_range(-10, 394) * 256 + 7, "y_pos": random.randi_range(-10, 458) * 256 + 3,
		"angle": random.randi_range(0, GameBoard.ANGLE_MASK), "speed": random.randi_range(0, 14 * 256),
		"damage": random.randi_range(1, 9), "radius": random.randi_range(1, 20 * 256), "age": 0, "size": 256,
		"home_delay": some.call(0.5, 0, 20, -1), "home_ease": random.randi_range(1, 8), "home_turn": random.randi_range(0, 90),
		"home_growth": random.randi_range(0, 20), "home_ramp": random.randi_range(1, 9),
		"pierce": some.call(0.3, 1, 9), "hit_wait": 0, "clears": 0,
		"accel": some.call(0.4, -90, 90), "top_speed": some.call(0.5, 256, 4000), "accel_frames": some.call(0.5, 1, 50, -1),
		"turn": some.call(0.3, -80, 80), "turn_frames": some.call(0.5, 1, 50, -1),
		"gravity_x": some.call(0.3, -900, 900), "gravity_y": some.call(0.3, -900, 900), "fall_x": 0, "fall_y": 0,
		"walls": random.randi_range(0, 15), "bounces": some.call(0.4, 1, 4), "wraps": some.call(0.4, 1, 4),
		"blast": some.call(0.25, 256, 60 * 256), "blast_near": random.randi_range(0, 2000),
		"beam": some.call(0.05, 1, 30), "holder": -1, "held_x": 0, "held_y": 0, "reach": 0, "from_bomb": random.randi_range(0, 1),
	}

# lasers: BulletCore's lasers (laser_step, laser_group_step, the shared
# group_clear / group_freeze) against the GDScript ones, whole state every
# frame, on a test card that uses every laser kind, step and X instruction on
# lasers. (The cards with lasers go through them in `core` too.) Its only
# bullets come from the lasers' events (EMIT / POP), so it checks they fired.
const LASER_CARDS := {   # card: how many kinds of lasers it must make
	"res://tests/cards/laser_core.txt": 3,
	"res://tests/stg/laser_moves.ir5f": 3,
}

# C++ and GDScript give the same lasers
func test_lasers(_cards: PackedStringArray) -> void:
	if BulletManager.CORE_VERSION < BulletManager.CORE_LASERS:
		print("  skipped: BulletCore older than version %d (no lasers)" % BulletManager.CORE_LASERS)
		return
	for name in LASER_CARDS:
		var a: GameState = Scenario.create(name, true)
		var b: GameState = Scenario.create(name, false)
		if a == null:
			fail("lasers: %s does not compile" % name)
			continue
		var kinds_seen := {}
		var most := 0
		var event_bullets := 0
		var ok := true
		var drawn: LaserRenderer = LaserRenderer.new(a.lasers)
		for f in frames(2400):
			a.play()
			b.play()
			if f % 23 == 0 and not is_same_mesh(drawn):
				fail("lasers: %s: C++ and GDScript draw them differently at frame %d" % [name, f + 1])
				ok = false
				break
			var live := 0
			for i in LaserManager.MAX_LASERS:
				if a.lasers.is_used[i]:
					kinds_seen[a.lasers.kind[i]] = true
					live += 1
			most = maxi(most, live)
			event_bullets = maxi(event_bullets, a.bullets.is_used.count(1))
			for i in LaserManager.MAX_LASERS:
				if f % 11 == 0 and a.lasers.is_used[i] and a.lasers.kind[i] == LaserState.Kind.FOLDED and not is_well_folded(a.lasers, i):
					fail("lasers: %s: a bounced laser has the wrong shape at frame %d" % [name, f + 1])
			if a.state_hash() != b.state_hash():
				var what := "the lasers" if GameState.object_values(a.lasers) != GameState.object_values(b.lasers) else "the state (not the lasers)"
				fail("lasers: %s: C++ and GDScript differ at frame %d, in %s" % [name, f + 1, what])
				ok = false
				break
		drawn.free()
		if ok and (kinds_seen.size() < LASER_CARDS[name] or event_bullets == 0):
			fail("lasers: %s made %d laser kinds of %d, %d bullets from events" % [name, kinds_seen.size(), LASER_CARDS[name], event_bullets])
			ok = false
		if ok:
			print("  ok %s   up to %d lasers and %d event bullets at once, %d kinds" % [name, most, event_bullets, kinds_seen.size()])

# Test for a bounced laser that's as long as it should be, along its corners,
# with its corners inside the field (it loses a unit or two to rounding at each)
func is_well_folded(l: LaserManager, i: int) -> bool:
	var along := 0.0
	var count: int = l.point_count[i]
	for k in count - 1:
		along += Vector2(l.point(i, k)).distance_to(Vector2(l.point(i, k + 1)))
		if k > 0 and l.outside(l.point(i, k).x, l.point(i, k).y):
			return false
	var expected := mini(l.length[i], l.travelled[i])
	return along <= expected + 4 * count and (along >= expected * 0.98 - 300 or count == LaserState.MAX_POINTS)

# Test for the same laser triangles from C++ and GDScript
func is_same_mesh(r: LaserRenderer) -> bool:
	r.build_gd()
	var twin := r.batches.map(func(b): return [b.points, b.uvs, b.colors, b.indices])
	r.build()
	for k in twin.size():
		var b := r.batches[k]
		if b.indices != twin[k][3] or b.points.size() != twin[k][0].size() or b.colors.size() != twin[k][2].size():
			return false
		for n in b.points.size():
			if not b.points[n].is_equal_approx(twin[k][0][n]) or b.uvs[n].distance_to(twin[k][1][n]) > 0.001 or not b.colors[n].is_equal_approx(twin[k][2][n]):
				return false
	return true

# C++ and GDScript draw the same
func test_draw(cards: PackedStringArray) -> void:
	# The records sent for a number of bullets: enough of them, never more than the pool
	var size := BulletRenderer.SMALLEST_UPLOAD
	for count in [1, 256, 257, 3000, 1100, 1000, GameBoard.MAX_BULLETS, 5, 2000]:
		size = BulletRenderer.fit_size(size, count)
		if size < count or size > GameBoard.MAX_BULLETS or (size > BulletRenderer.SMALLEST_UPLOAD and count * 4 <= size):
			fail("draw: %d records sent for %d bullets" % [size, count])
	if not BulletManager.HAS_CORE:
		print("  skipped: BulletCore not loaded")
		return
	for c in cards:
		var game = Scenario.create(cards_dir + "/" + c)
		if game == null:
			continue
		var r := BulletRenderer.new(game.bullets)
		var ok := true
		for f in frames(600):
			game.play()
			if f % 10 != 0:
				continue
			# The live bullets, then the cancel fades after them (version 3 draws those in C++ too)
			var with_fades := BulletManager.CORE_VERSION >= BulletManager.CORE_POOLS
			var counts_gd := r.fill_buffers()
			if with_fades:
				counts_gd = r.fill_fades_gd(counts_gd)
			var big := r.buffer_big.slice(0, counts_gd.x * BulletRenderer.RECORD)
			var small := r.buffer_small.slice(0, counts_gd.y * BulletRenderer.RECORD)
			var huge := r.buffer_huge.slice(0, counts_gd.z * BulletRenderer.RECORD)
			var counts_cpp: Vector3i = ClassDB.class_call_static(&"BulletCore", &"fill_multimesh", r, game.bullets,
					BulletRenderer.ROT_COS, BulletRenderer.ROT_SIN, BulletRenderer.CELL_U, BulletRenderer.CELL_V, BulletRenderer.CELL_BOX, BulletManager.CORE_CONSTANTS)
			if with_fades:
				counts_cpp = ClassDB.class_call_static(&"BulletCore", &"fill_fades", r, game.bullets.fades, counts_cpp,
						BulletRenderer.ROT_COS, BulletRenderer.ROT_SIN, BulletRenderer.CELL_U, BulletRenderer.CELL_V, BulletRenderer.CELL_BOX, BulletManager.CORE_CONSTANTS)
			if counts_cpp != counts_gd or not is_same_drawing(r.buffer_big.slice(0, counts_cpp.x * BulletRenderer.RECORD), big) \
					or not is_same_drawing(r.buffer_small.slice(0, counts_cpp.y * BulletRenderer.RECORD), small) \
					or not is_same_drawing(r.buffer_huge.slice(0, counts_cpp.z * BulletRenderer.RECORD), huge):
				if game.bullets.spawn_effects_used and BulletManager.CORE_VERSION < BulletManager.CORE_SPAWN_EFFECT:
					# Expected: this BulletCore predates the spawn effect (the game draws in GDScript then)
					print("  -- %s: uses BSP, BulletCore too old to draw it (rebuild the .dll to compare)" % c)
					ok = false
					break
				fail("draw: %s: C++ and GDScript buffers differ at frame %d" % [c, f + 1])
				ok = false
				break
		for node in r.body_nodes + r.core_nodes:
			node.free()
		if ok:
			print("  ok ", c)

# Test for the same buffers. Only drawing, so the last digit can differ: the
# cos of a falling bullet comes from two math libraries
func is_same_drawing(a: PackedFloat32Array, b: PackedFloat32Array) -> bool:
	if a == b:
		return true
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(a[i] - b[i]) > 0.00001:
			return false
	return true

# Rollback replays the same frames
func test_rollback(cards: PackedStringArray) -> void:
	for c in cards:
		var game = Scenario.create(cards_dir + "/" + c)
		if game == null:
			continue
		# Play, save, play on recording hashes, restore, replay: same hashes
		for f in frames(400):
			game.play()
		var saved = game.snapshot()
		var first := PackedInt64Array()
		for f in frames(200):
			game.play()
			first.append(game.state_hash())
		var ok := true
		for attempt in 2:   # the same snapshot, restored twice
			game.restore(saved)
			for f in first.size():
				game.play()
				if game.state_hash() != first[f]:
					fail("rollback: %s: replay %d after restore differs at frame %d" % [c, attempt + 1, f + 1])
					ok = false
					break
			if not ok:
				break
		check_unused_slots(game)
		if ok:
			print("  ok ", c)

# A save leaves out the bullet slots never used: they must be full of 0
func check_unused_slots(game: GameState) -> void:
	var used := game.bullets.count_used()
	for part: Object in [game.bullets, game.rules]:
		for name in GameState.saved_names(part)[GameState.Kind.PER_BULLET]:
			var above: Variant = part.get(name).slice(used)
			if above.count(0) != above.size():
				fail("rollback: %s isn't 0 above slot %d, the highest used: it wouldn't be saved" % [name, used])

# A test game for the player tests
func player_game(card: String, use_core: bool) -> GameState:
	var game: GameState = Scenario.create(cards_dir + "/" + card, use_core)
	if game != null:
		game.player.infinite_lives = true
		game.player.power = PlayerState.MAX_POWER
	return game

# Plays every card with the player
func test_player(cards: PackedStringArray) -> void:
	for c in cards:
		var a := player_game(c, BulletManager.HAS_CORE)
		if a == null:
			continue
		var b := player_game(c, false) if BulletManager.HAS_CORE else null
		var ok := true
		var usec := 0
		for f in frames(900):
			var t := Time.get_ticks_usec()
			a.play_player()
			usec += Time.get_ticks_usec() - t
			if b != null:
				b.play_player()
				if a.state_hash() != b.state_hash():
					fail("player: %s: C++ and GDScript differ at frame %d" % [c, f + 1])
					ok = false
					break
		if not ok:
			continue
		# Rollback: save, play on, restore, replay
		var saved := a.snapshot()
		var first := PackedInt64Array()
		for f in frames(200):
			a.play_player()
			first.append(a.state_hash())
		a.restore(saved)
		for f in first.size():
			a.play_player()
			if a.state_hash() != first[f]:
				fail("player: %s: replay after restore differs at frame %d" % [c, f + 1])
				ok = false
				break
		if ok:
			var p := a.player
			print("  ok %s   %.2f ms/frame   score %d  graze %d  deaths %d  bombs %d  power %d" % [
					c, usec / 1000.0 / frames(900), p.score, p.graze, p.deaths, p.bombs_used, p.power])

# ---------------------------------------------------------------------------
# hitbox: every collision hits exactly at the edge the F11 overlay draws, one
# unit closer hits, one unit farther doesn't. Bullets of every type (default
# radius, BSZ scaling, no hit while spawning), BST resetting BHB, lasers
# (beam, its warning, moving lasers), enemy bodies, and the death / respawn
# timing.
# ---------------------------------------------------------------------------

# The bullet pool never fills up
func test_limits(cards: PackedStringArray) -> void:
	var regex := RegEx.create_from_string("(?:#|//)\\s*test:\\s*max_bullets\\s+(\\d+)")
	for c in cards:
		var text := FileAccess.get_file_as_string(cards_dir + "/" + c)
		var found := regex.search(text)
		var limit := found.get_string(1).to_int() if found else -1
		var game = Scenario.create(cards_dir + "/" + c)
		if game == null:
			continue
		var peak := 0
		for f in frames(1800):
			game.play()
			peak = maxi(peak, game.bullets.is_used.count(1))
		if peak >= GameBoard.MAX_BULLETS:
			fail("limits: %s fills the whole bullet pool (%d)" % [c, GameBoard.MAX_BULLETS])
		elif limit != -1 and peak > limit:
			fail("limits: %s peaks at %d bullets, its limit is %d" % [c, peak, limit])
		else:
			print("  ok %s: peak %d%s" % [c, peak, (" (limit %d)" % limit) if limit != -1 else ""])

# Every background value
func scenery_fingerprint(scenery: SceneryState) -> String:
	var values := []
	for part: Object in [scenery, scenery.planes, scenery.objects]:
		for name in GameState.state_names(part):
			values.append(part.get(name))
	return var_to_str(values)

# Every stage works
func test_stages(_cards: PackedStringArray) -> void:
	var files := stage_files()
	for id in SceneryCatalog.BOXES:
		for part in ["side", "cap"]:
			if SceneryCatalog.box_face(id, part).get_image().detect_alpha() != Image.ALPHA_NONE:
				fail("stages: %s's box has transparent pixels (%s, SceneryCatalog.BOXES)" % [ECLNames.Props.keys()[id], part])
	if files.is_empty():
		print("  -- no stage scripts in ", stages_dir)
	for path in files:
		var f := path.get_file()
		var game = Scenario.create_stage(path)
		if game == null:
			fail("stages: %s does not compile" % f)
			continue
		var before := scenery_fingerprint(game.scenery)
		for n in frames(1200):
			game.advance()
		if scenery_fingerprint(game.scenery) == before:
			fail("stages: %s: the background never changed" % f)
			continue
		var saved = game.snapshot()
		var first := PackedInt64Array()
		for n in frames(1200):
			game.advance()
			first.append(game.state_hash())
		var ok := true
		for attempt in 2:
			game.restore(saved)
			for n in first.size():
				game.advance()
				if game.state_hash() != first[n]:
					fail("stages: %s: replay %d after restore differs at frame %d" % [f, attempt + 1, n + 1])
					ok = false
					break
			if not ok:
				break
		if ok:
			print("  ok ", f)

# ---------------------------------------------------------------------------
# The .ir5f language
# ---------------------------------------------------------------------------
