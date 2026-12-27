extends "res://tests/test_group.gd"
# Slow motion (set_game_speed, SLO): the same game, only slower. No test can
# say if it looks smooth: only that things are drawn between two frames.

const FRAMES := 400   # of the world
const CARDS := ["06_snowflakes", "12_ribbons", "13_still_water", "20_last_light"]   # rotations, lasers, zones, a fast one
const HALF := 128
const COMMON := "class Rice : Bullet { shape = Shape.RICE; color = Color.RED; }\n"

func test_slow_motion(cards: PackedStringArray) -> void:
	for path in cards:
		if path.get_file().get_basename() in CARDS:
			check_same_game(cards_dir + "/" + path, HALF)
			check_same_game(cards_dir + "/" + path, 60)
	check_ramp()
	for spares in [false, true]:
		check_keys(spares)
	check_player()
	check_end()
	await check_drawing()

func expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		fail("slow_motion: %s: %s, not %s" % [what, got, wanted])

# A game from the text of a card
func game_of(code: String) -> GameState:
	var path := "user://slow_%d.ir5f" % hash(code)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(COMMON + code)
	file.close()
	var game: GameState = Scenario.create(path)
	DirAccess.remove_absolute(path)
	if game == null:
		fail("slow_motion: a test card doesn't compile")
	return game

# Everything of a game but its speed, and the music's time, which isn't slowed
func world_of(game: GameState) -> int:
	var values := []
	for part: Object in game.parts():
		if part != game.speed:
			var of_part := GameState.object_values(part)
			var at := of_part.find("music_time")
			if at != -1:
				of_part[at + 1] = 0
			values.append(of_part)
	return hash(values)

# A slowed game goes through the frames of a normal one, and back in time too
func check_same_game(path: String, speed: int) -> void:
	var normal: GameState = Scenario.create(path)
	var slow: GameState = Scenario.create(path)
	slow.speed.change(speed, 0, false, 0, slow.enemies.generation[0], 0)
	var title := "%s at %d/256" % [path.get_file(), speed]
	var saved := {}
	var saved_at := 0
	var end := 0
	for n in FRAMES:
		var input: int = Scenario.scripted_input(n)
		normal.step(input)
		slow.step(input)
		while slow.speed.is_between:
			if n == FRAMES / 2 and saved.is_empty():
				saved = slow.snapshot()   # between two frames of the world
				saved_at = n
			slow.step(input)
		if world_of(normal) != world_of(slow):
			fail("slow_motion: %s: not the same game any more at frame %d" % [title, n])
			return
	end = slow.state_hash()
	slow.restore(saved)
	slow.speed.is_between = true
	for n in range(saved_at, FRAMES):
		while slow.speed.is_between:
			slow.step(Scenario.scripted_input(n))
		if n < FRAMES - 1:
			slow.step(Scenario.scripted_input(n + 1))
	expect(title + ", played again from the middle", slow.state_hash(), end)
	print("  ok %s: %d frames, the same as at normal speed" % [title, FRAMES])

# How many frames the world lives through, and the way to a speed
func check_ramp() -> void:
	for speed in [26, 100, 128, 200, 255]:
		var clock := GameSpeed.new()
		clock.change(speed, 0, false, 0, 0, 0)
		var moved := 0
		for n in 2560:
			moved += int(clock.next_frame(0))
		expect("frames at %d/256" % speed, moved, speed * 10)
	var clock := GameSpeed.new()
	clock.change(56, 20, false, 0, 0, 0)
	var speeds := []
	for n in 20:
		clock.next_frame(0)
		speeds.append(clock.speed)
	expect("the speed on the way", [speeds[0], speeds[9], speeds[19], clock.change_left], [246, 156, 56, 0])
	clock.change(256, 10, false, 0, 0, 0)
	for n in 10:
		clock.next_frame(0)
	expect("back to normal, with nothing left", GameState.object_values(clock), GameState.object_values(GameSpeed.new()))

# A key pressed for one frame counts once, wherever it falls
func check_keys(spares: bool) -> void:
	for offset in 8:
		var game := game_of("class C : SpellCard { name = 'C'; int seen = 0; void main() { set_game_speed(0.25x, player=%s); forever { if (Player.is_pressed(Key.BOMB)) { This.seen++; print(This.seen); } wait(1f); } } }" % ("false" if spares else "true"))
		if game == null:
			return
		while game.speed.is_normal() and game.frame < 200:
			game.step(0)
		var printed := 0
		for n in 60:
			game.step(PlayerState.IN_BOMB if n == 20 + offset else 0)
			printed += game.enemies.prints.size()
		expect("bombs used, pressed on frame %d (player spared: %s)" % [offset, spares], game.player.bombs_used, 1)
		expect("times a script saw the key", printed, 1)

# With player=false, the player and their shots go at full speed
func check_player() -> void:
	var moved := []
	for spares in ["true", "false"]:
		var game := game_of("class C : SpellCard { name = 'C'; void main() { set_game_speed(0.25x, player=%s); Rice.fire(90deg, 1px, at=(10px, 10px)); wait(900f); } }" % spares)
		if game == null:
			return
		while game.speed.is_normal() and game.frame < 200:
			game.step(0)
		var x := game.player.x_pos
		var y := game.bullets.y_pos[game.bullets.is_used.find(1)]
		for n in 40:
			game.step(PlayerState.IN_LEFT)
		moved.append([(x - game.player.x_pos) / game.player.normal_speed, (game.bullets.y_pos[game.bullets.is_used.find(1)] - y) / 256])
	expect("frames moved by the player and a bullet in 40", moved, [[10, 10], [40, 10]])

# It ends with the attack, and with its enemy
func check_end() -> void:
	var game := game_of("""class One : SpellCard { name = 'One'; hp = 100; time = 2s; void main() { set_game_speed(0.5x); wait(900f); } }
		class Two : SpellCard { name = 'Two'; hp = 100; time = 20s; void main() { wait(30f); summon(Slow, at=This); wait(900f); } }
		class Slow : Enemy { hp = 9; void main() { set_game_speed(0.5x); wait(20f); disappear(); } }
		class B : Boss { name = 'B'; bars = [[One, Two]]; }""")
	if game == null:
		return
	var seen := []
	for n in 900:
		game.step(0)
		var now := [game.enemies.spell_name[0], game.speed.is_normal()]
		if game.enemies.spell_active[0] and (seen.is_empty() or seen[-1] != now):
			seen.append(now)
	expect("when it's slow", seen, [["One", true], ["One", false], ["Two", true], ["Two", false], ["Two", true]])

# What's drawn is in between, and the game keeps its own numbers
func check_drawing() -> void:
	var game := game_of("""class C : SpellCard { name = 'C'; void main() {
		set_game_speed(0.25x); Rice.fire(90deg, 4px, at=(10px, 10px)); Rice.fire_curved_laser(90deg, speed=4px, length=20f, curve=0deg, width=6px, at=(40px, 10px)); Rice.fire_beam(0deg, length=90px, width=6px, warning=9f, duration=900f); wait(900f); } }""")
	if game == null:
		return
	var field := FieldRenderer.for_game(game)
	runner.root.add_child(field)
	while game.speed.is_normal() and game.frame < 200:
		game.step(0)
	for layer: CanvasItem in [field.ring_layer, field.enemy_layer, field.shot_layer, field.item_layer, field.player_layer, field.hitbox_layer, field.effects.front, field.effects.back]:
		expect("what draws a layer", layer.draw.get_connections().size(), 1)
	var shown := []
	var heads := []
	for n in 60:
		game.step(PlayerState.IN_LEFT)
		var was := game.state_hash()
		field.refresh()
		if n >= 20:
			field.motion.draw(func():
				shown.append(game.bullets.y_pos[game.bullets.is_used.find(1)])
				heads.append(game.lasers.point(game.lasers.kind.find(LaserState.Kind.CURVE), 0).y))
		if n % 20 == 0:
			await runner.process_frame
		expect("the game after it was drawn", game.state_hash(), was)
	for list: Array in [shown, heads]:
		var steps := {}
		for k in range(1, list.size()):
			steps[list[k] - list[k - 1]] = true
		expect("how far a thing at 4 px goes in a frame, at a quarter of the speed", steps.keys(), [256])
	field.queue_free()
