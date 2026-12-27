extends "res://tests/test_group.gd"
# Ghost bullets and lasers (Ghosts): what can hit and when, in C++ and in
# GDScript. That both do the same with anything: the random group.

const COMMON := "class Rice : Bullet { shape = Shape.RICE; color = Color.RED; }\n"
var core := true

func test_ghosts(_cards: PackedStringArray) -> void:
	check_numbers()
	for with_core in ([true, false] if BulletManager.HAS_CORE else [false]):
		core = with_core
		check_hits()
		check_life()
		check_shots()
		check_all()
		check_lasers()
		check_setup()
	check_drawing()
	check_hash()

func expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		fail("ghosts (%s): %s: %s, not %s" % ["C++" if core else "GDScript", what, got, wanted])

# A game from the text of a card, at the start of its attack
func game_of(code: String) -> GameState:
	var path := "user://ghost_%d_%d.ir5f" % [OS.get_process_id(), hash(code)]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(COMMON + code)
	file.close()
	var game: GameState = Scenario.create(path, core)
	DirAccess.remove_absolute(path)
	if game == null:
		fail("ghosts: a test card doesn't compile")
	return game

# Its first bullet, -1 if there's none in 200 frames
func first_bullet(game: GameState) -> int:
	while game.bullets.is_used.find(1) == -1 and game.frame < 200:
		game.step(0)
	return game.bullets.is_used.find(1)

func check_numbers() -> void:
	var ghost := Ghosts.change(100, 0, true, 40)
	expect("becoming a ghost", [100, 110, 120, 140, 999].map(func(age): return [Ghosts.can_hit(age, ghost), Ghosts.share(age, ghost)]),
			[[false, 0], [false, 64], [false, 128], [false, 256], [false, 256]])
	var solid := Ghosts.change(200, ghost, false, 20)
	expect("becoming solid", [200, 210, 219, 220, 999].map(func(age): return [Ghosts.can_hit(age, solid), Ghosts.share(age, solid)]),
			[[false, 256], [false, 128], [false, 12], [true, 0], [true, 0]])
	var back := Ghosts.change(110, ghost, false, 40)   # a quarter of a ghost: a quarter of the way back
	expect("back in the middle", [Ghosts.share(110, back), Ghosts.can_hit(119, back), Ghosts.can_hit(120, back)], [64, false, true])
	expect("nothing to change", [Ghosts.change(5, 0, false, 9), Ghosts.change(5, 16, false, 9), Ghosts.change(150, ghost, true, 9), Ghosts.change(300, solid, false, 9)], [0, 16, ghost, solid])
	expect("fired as a ghost", [Ghosts.can_hit(0, Ghosts.GHOST), Ghosts.share(0, Ghosts.GHOST), Ghosts.opacity(0, Ghosts.GHOST)], [false, 256, Ghosts.OPACITY])
	expect("a spawn effect", [Ghosts.can_hit(15, 16), Ghosts.can_hit(16, 16), Ghosts.share(3, 16)], [false, true, 0])

# On the player: nothing happens before it's solid
func check_hits() -> void:
	var game := game_of("""class G : Bullet { shape = Shape.RICE; color = Color.RED; ghost = true; void main() { wait(30f); set_ghost(false, over=20f); wait(900f); } }
		class C : SpellCard { name = 'C'; void main() { wait(5f); G.fire(90deg, 0px, at=Player); wait(900f); } }""")
	if game == null:
		return
	var i := first_bullet(game)
	var hit_at := -1
	while hit_at == -1 and game.frame < 400:
		if game.player.state == PlayerState.State.HIT:
			hit_at = game.bullets.age[i]
		else:
			game.step(0)
	expect("the age at which it hits, and the grazes before", [hit_at, game.player.graze], [51, 0])

# It flies and bounces, and bombs and clear_bullets take it
func check_life() -> void:
	var card := """class G : Bullet { shape = Shape.RICE; color = Color.RED; ghost = %s; bounces = 1; }
		class C : SpellCard { name = 'C'; void main() { G.fire(170deg, 3px, at=(60px, 100px)); wait(60f); print(clear_bullets()); wait(900f); } }"""
	var paths := []
	for ghost in ["true", "false"]:
		var game := game_of(card % ghost)
		if game == null:
			return
		var i := first_bullet(game)
		var path := []
		var printed := []
		for n in 80:
			path.append([game.bullets.is_used[i], game.bullets.x_pos[i], game.bullets.y_pos[i]])
			game.step(0)
			printed.append_array(game.enemies.prints)
		paths.append(path)
		expect("bullets cleared (ghost: %s)" % ghost, printed.size(), 1)
		expect("cleared (ghost: %s)" % ghost, game.bullets.is_used.count(1), 0)
	expect("the way of a ghost is the way of a bullet", paths[0] == paths[1], true)
	# Around the player, and all the way up
	var left := []
	for ghost in ["true", "false"]:
		var game := game_of("""class G : Bullet { shape = Shape.RICE; color = Color.RED; ghost = %s; }
			class C : SpellCard { name = 'C'; void main() { for (int k = 0; k < 10; k++) { G.fire_ring(20, speed=0px, start_distance=20px + k * 20px, at=Player); } wait(900f); } }""" % ghost)
		if game == null:
			return
		game.player.invincible = 9999
		first_bullet(game)
		var counts := []
		for n in 200:
			game.step(PlayerState.IN_BOMB)
			counts.append(game.bullets.is_used.count(1))
		left.append(counts)
	expect("a bomb clears ghosts as it clears bullets", left[0] == left[1], true)
	expect("a bomb clears some", left[0][-1] < left[0][0], true)

# Shots and other bullets go through it
func check_shots() -> void:
	for ghost in [true, false]:
		var game := game_of("""class G : Bullet { shape = Shape.BIG_ORB; color = Color.RED; ghost = %s; hp = 1; void on_touch(Rice other) { print(9); } }
			class C : SpellCard { name = 'C'; void main() { G.fire(90deg, 0px, at=Player + (0px, -90px)); Rice.fire(90deg, 0px, at=Player + (0px, -90px)); wait(900f); } }""" % ghost)
		if game == null:
			return
		first_bullet(game)
		var touches := game.enemies.prints.size()
		for n in 60:
			game.step(PlayerState.IN_SHOT)
			touches += game.enemies.prints.size()
		expect("shot down, touched (ghost: %s)" % ghost, [game.bullets.is_used.count(1), touches], [2, 0] if ghost else [1, 1])

# A whole class, and a group
func check_all() -> void:
	var game := game_of("""class Star : Bullet { shape = Shape.STAR; color = Color.RED; }
		class C : SpellCard { name = 'C'; Group some; void main() { Rice.fire_ring(10, speed=0.2px); Star.fire_ring(5, speed=0.2px); wait(5f); Rice.all.set_ghost(); wait(20f); Rice.all.set_ghost(false, over=10f); wait(900f); } }""")
	if game == null:
		return
	first_bullet(game)
	var harmless := []
	for n in 60:
		var count := 0
		for i in 15:
			count += int(game.bullets.is_harmless(i))
		if harmless.is_empty() or harmless[-1] != count:
			harmless.append(count)
		game.step(0)
	expect("bullets that can't hit", harmless, [0, 10, 0])

func check_lasers() -> void:
	# A class that fires ghosts, its steps, an order to one, and one to all
	var game := game_of("""class Ray : Bullet { shape = Shape.LASER; color = Color.RED; ghost = true; }
		class Flying : Bullet { shape = Shape.LASER; color = Color.RED; void main() { set_ghost(true); wait(30f); set_ghost(false, over=10f); } }
		class C : SpellCard { name = 'C'; void main() {
			Laser beam = Ray.fire_beam(90deg, length=400px, width=20px, warning=0f, duration=900f, at=Player + (0px, -200px));
			Flying.fire_laser(90deg, 0.1px, length=20px, width=8px, at=(20px, 20px));
			wait(40f); beam.set_ghost(false, over=20f); wait(30f); Ray.all.set_ghost(true);
			wait(10f); beam.set_ghost(false); wait(5f); beam.set_ghost(true); wait(900f); } }""")
	if game == null:
		return
	while game.lasers.is_used.count(1) < 2 and game.frame < 200:
		game.step(0)
	game.player.never_hit = true   # a death would clear them
	var hurts := [[], []]
	var start := game.frame
	for n in 100:
		for k in 2:
			var now := game.lasers.is_harmful(k)
			if hurts[k].is_empty() or hurts[k][-1][1] != now:
				hurts[k].append([game.frame - start, now])
		if n in [30, 65, 90]:   # the player stands in it
			expect("the beam hits at frame %d" % n, game.lasers.hits(game.player.x_pos, game.player.y_pos, 512), n == 65)
			if core:
				var touched: Vector3i = ClassDB.class_call_static(&"BulletCore", &"player_check", game.bullets, game.lasers, game.rules, game.player.x_pos, game.player.y_pos, 512, 4096, Math.sin_table, BulletManager.CORE_CONSTANTS)
				expect("the beam hits in C++ at frame %d" % n, touched.z, int(n == 65))
		game.step(0)
	expect("when the beam hurts", hurts[0].map(func(h): return h[1]), [false, true, false, true, false])
	expect("for how long", hurts[0][2][0] - hurts[0][1][0] if hurts[0].size() == 5 else -1, 11)   # the frame of an order is the first of its 20
	expect("when the other one hurts", hurts[1].map(func(h): return h[1]).slice(-2), [false, true])

# What one class sets doesn't leak in the next one's bullets
func check_setup() -> void:
	var game := game_of("""class G : Bullet { shape = Shape.RICE; color = Color.RED; ghost = true; spawn_time = 10f; }
		class S : Bullet { shape = Shape.RICE; color = Color.RED; spawn_time = 10f; }
		class C : SpellCard { name = 'C'; void main() { repeat 2 { G.fire(0deg, 0px); S.fire(0deg, 0px); Rice.fire(0deg, 0px); wait(1f); } wait(900f); } }""")
	if game == null:
		return
	first_bullet(game)
	game.step(0)
	game.step(0)
	expect("their setups", Array(game.bullets.spawn_frames.slice(0, 6)), [Ghosts.GHOST, 10, 0, Ghosts.GHOST, 10, 0])
	# Fired while time is stopped, bullets are there at once: ghosts stay ghosts
	game.bullets.age.fill(0)
	game.bullets.show_new()
	expect("while time is stopped", Array(game.bullets.spawn_frames.slice(0, 3)), [Ghosts.GHOST, 0, 0])

# See-through and without a white core, the same in C++ and GDScript; cleared, it fades out from there
func check_drawing() -> void:
	core = BulletManager.HAS_CORE
	var game := game_of("""class G : Bullet { shape = Shape.RICE; color = Color.RED; ghost = true; void main() { wait(20f); set_ghost(false, over=20f); wait(900f); } }
		class C : SpellCard { name = 'C'; void main() { G.fire(90deg, 1px); G.fire_laser(90deg, 1px, length=20px, width=8px); wait(900f); } }""")
	if game == null:
		return
	var i := first_bullet(game)
	var renderer := BulletRenderer.new(game.bullets)
	for age in [5, 30, 45]:
		while game.bullets.age[i] < age:
			game.step(0)
		var share := Ghosts.share(age, game.bullets.spawn_frames[i])
		for with_core in ([true, false] if core else [false]):
			renderer.use_core = with_core
			renderer.draw()
			var drawn := renderer.buffer_small.slice(10, 12)
			expect("drawn at age %d: core and opacity" % age, drawn, PackedFloat32Array([1.0 - share / 256.0, Ghosts.opacity(age, game.bullets.spawn_frames[i]) / 256.0]))
	expect("half solid, then solid", [Ghosts.share(30, game.bullets.spawn_frames[i]) in range(100, 156), Ghosts.share(45, game.bullets.spawn_frames[i])], [true, 0])
	for with_core in ([true, false] if core else [false]):
		game.bullets.use_core = with_core
		game.bullets.is_used[i] = 1
		game.bullets.spawn_frames[i] = Ghosts.GHOST
		game.bullets.fades.clear()
		game.bullets.group_cancel(-1, 8)
		var fade := game.bullets.fades.is_used.find(1)
		expect("the opacity it fades out from", game.bullets.fades.alpha[fade], 255 * Ghosts.OPACITY / 256)
	for node in renderer.body_nodes + renderer.core_nodes:
		node.free()

# A game with no ghost laser has the hash it had before there were any
func check_hash() -> void:
	var lasers := LaserManager.new()
	expect("in the hash without ghosts", GameState.object_values(lasers).has("ghost"), false)
	lasers.ghost[3] = Ghosts.GHOST
	expect("in the hash with one", GameState.object_values(lasers).has("ghost"), true)
