extends "res://tests/test_group.gd"
# What each game owns, and the README's example (test "two_games").

const BOTH_FRAMES := 600
const HASH_EVERY := 60
const LOADED_FIRST := "res://tests/stages/pillar_hall.ir5f"   # so no script has the number it had alone

# Each pair is played one alone, then the second after the first with its
# scripts still loaded, then both at once, a frame each in turn, with other
# scripts loaded first: neither changes the other, nor do the scripts' numbers
func test_two_games(cards: PackedStringArray) -> void:
	var pairs := [["res://tests/stages/lantern_road.ir5f", "res://tests/stages/pillar_hall.ir5f"],
			["res://tests/stages/lantern_road.ir5f", "res://tests/stages/lantern_road.ir5f"]]   # the same one, with another player
	for k in range(0, cards.size(), 2):
		pairs.append([cards_dir + "/" + cards[k], cards_dir + "/" + cards[(k + 1) % cards.size()]])
	for pair in pairs:
		var alone := []
		for who in 2:
			ECLScripts.clear()
			alone.append(play_together([start_game(pair[who], who)], [who])[0])
		ECLScripts.clear()
		play_together([start_game(pair[0], 0)], [0], HASH_EVERY)
		compare(pair, "after the other", alone[1], play_together([start_game(pair[1], 1)], [1])[0], 1)
		ECLScripts.clear()
		ECLParser.load_ecl(LOADED_FIRST)
		var both := play_together([start_game(pair[0], 0), start_game(pair[1], 1)], [0, 1])
		for who in 2:
			compare(pair, "at once", alone[who], both[who], who)
	print("  ok %d pairs of games" % pairs.size())
	await play_readme()

# Player 0 or player 1: another shot type, seed and difficulty
func start_game(path: String, who: int) -> GameState:
	var game := GameState.new(100 + who, PlayerState.new(Character.load_id("reimu", who)))
	game.enemies.level = 1 + who
	if path.contains("/stages/"):
		game.enemies.start_stage(path)
	else:
		game.enemies.set_ecl_script(game.enemies.spawn(Vector2i(192 * 256, 100 * 256), 1000, 0, 32 * 256, 0, true), ECLParser.load_ecl(path))
	return game

# A frame of each in turn. players: who plays each one. The hashes of each one, now and then
func play_together(games: Array, players: Array, how_long := BOTH_FRAMES) -> Array:
	var hashes := games.map(func(_g): return [])
	for n in how_long:
		for k in games.size():
			games[k].step(Scenario.scripted_input(n + 137 * players[k]))
			if n % HASH_EVERY == HASH_EVERY - 1:
				hashes[k].append(games[k].state_hash())
	return hashes

func compare(pair: Array, how: String, alone: Array, now: Array, who: int) -> void:
	for n in alone.size():
		if alone[n] != now[n]:
			fail("two_games: %s and %s, %s: game %d isn't the same from frame %d" % [pair[0].get_file(), pair[1].get_file(), how, who + 1, (n + 1) * HASH_EVERY])
			return

# The example of the README is a scene that works
func play_readme() -> void:
	var code := FileAccess.get_file_as_string("res://README.md").get_slice("```gdscript\n", 1).get_slice("```", 0)
	var example := GDScript.new()
	example.source_code = code
	if example.reload() != OK:
		fail("two_games: the README's example has mistakes")
		return
	var scene: Node2D = example.new()
	runner.root.add_child(scene)
	for n in 30:
		await runner.physics_frame
	if scene.game.frame < 20 or scene.game.enemies.stage_finished() or scene.screen.get_parent() != scene:
		fail("two_games: the README's example doesn't play: %d frames" % scene.game.frame)
	scene.free()
	print("  ok the README's example")
