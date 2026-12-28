extends "res://tests/test_group.gd"
# Long runs and restarts (test "long").
#
#   --minutes 60      plays that long in one go, instead of 10 (3600 frames each)

const RESTARTS := 100
const WARM := 10            # restarts before it's measured: images, fonts and pools are loaded once
const MORE_OBJECTS := 20    # fine between the two: a few small caches still fill up. One more each time is 90
const MORE_MEMORY := 200000 # bytes
const CARD_FRAMES := 1100   # each card, in the long run
# Kept for the next bullets, up to a limit
const GROWS_TO := {
	"BulletManager.paths": BulletState.MAX_PATHS * BulletState.PATH_SIZE,
	"BulletManager.step_list_numbers": BulletState.STEP_LISTS,
	"BulletManager.step_lists": BulletState.STEP_LISTS * BulletState.MAX_STEPS * BulletState.STEP_SIZE,
}
const EMPTY_FRAMES := 1200  # then everything has this long to leave by itself

# ---------------------------------------------------------------------------
# Restarts
# ---------------------------------------------------------------------------

func test_long(cards: PackedStringArray) -> void:
	await restart("the spell test", "res://scenes/spell_test.tscn", func(scene): scene.start())
	StagePlayer.chosen_stage = "res://tests/stages/lantern_road.ir5f"
	await restart("a stage", "res://scenes/stage_player.tscn", func(_scene): runner.reload_current_scene())
	play_for_long(cards)

# What's alive: [objects, bytes, nodes, scripts]
func count_alive() -> Array:
	return [int(Performance.get_monitor(Performance.OBJECT_COUNT)), OS.get_static_memory_usage(),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), ECLScripts.scripts.size()]

func restart(what: String, scene: String, again: Callable) -> void:
	runner.change_scene_to_file(scene)
	await wait_frames(3)
	var warm := []
	for k in range(1, RESTARTS + 1):
		again.call(runner.current_scene)
		await wait_frames(3)
		if k == WARM:
			warm = count_alive()
	var now := count_alive()
	runner.current_scene.free()
	if now[0] - warm[0] > MORE_OBJECTS or now[1] - warm[1] > MORE_MEMORY or now[2] != warm[2] or now[3] != warm[3]:
		fail("long: restarting %s %d times: %s objects, bytes, nodes and scripts, %s after %d" % [what, RESTARTS, now, warm, WARM])
	else:
		print("  ok %s restarted %d times: %+d objects, %+d bytes since number %d" % [what, RESTARTS, now[0] - warm[0], now[1] - warm[1], WARM])

func wait_frames(count: int) -> void:
	for k in count:
		await runner.physics_frame
	await runner.process_frame

# ---------------------------------------------------------------------------
# A long game
# ---------------------------------------------------------------------------

# Every card one after the other in one game, by a player who bombs and dies.
# After each one, everything must go away by itself
func play_for_long(cards: PackedStringArray) -> void:
	var total: int = runner.number_after("--minutes", 10) * 3600
	ECLScripts.clear()
	var game: GameState = Scenario.new(12345)
	game.player.infinite_lives = true
	var deaths := 0
	var bombs := 0
	var biggest := {}    # variable of the game -> how many values it held
	var memory := 0      # after every card once
	var k := 0
	while game.frame < total:
		var card := cards[k % cards.size()]
		k += 1
		var boss := game.enemies.spawn(Vector2i(192 * 256, 100 * 256), 100000, 0, 32 * 256, 0, true)
		game.enemies.set_ecl_script(boss, ECLParser.load_ecl(cards_dir + "/" + card))
		for n in CARD_FRAMES:
			var before := game.player.state
			var had := game.player.bombs
			game.play_player()
			deaths += int(game.player.state == PlayerState.State.DEAD and before != PlayerState.State.DEAD)
			bombs += int(game.player.bombs < had)
		for e in GameBoard.MAX_ENEMIES:
			if game.enemies.is_used[e]:
				game.enemies.delete_enemy(e)
		var n := 0
		while n < EMPTY_FRAMES and left_in(game) != "":
			game.step(0)
			n += 1
		if left_in(game) != "":
			fail("long: %d frames after %s, there's still %s" % [n, card, left_in(game)])
			return
		# The second time through the cards, nothing is bigger than it ever was the first time
		var size := size_of(game)
		for name in size:
			if k <= cards.size():
				biggest[name] = maxi(biggest.get(name, GROWS_TO.get(name, 0)), size[name])
			elif size[name] > biggest[name]:
				fail("long: %s grows: %d values after %s, %d at most when every card was played once" % [name, size[name], card, biggest[name]])
				biggest[name] = size[name]
		if k == cards.size():
			memory = OS.get_static_memory_usage()
	print("  ok %d minutes in one go: %d cards, %d deaths, %d bombs" % [game.frame / 3600, k, deaths, bombs])
	if k <= cards.size():
		fail("long: too short to play a card twice")
	elif OS.get_static_memory_usage() - memory > MORE_MEMORY:
		fail("long: %d more bytes since every card was played once" % (OS.get_static_memory_usage() - memory))
	if deaths == 0 or bombs == 0:
		fail("long: the player never dies (%d) or never bombs (%d)" % [deaths, bombs])

# What's still in the pools, "" if nothing is
func left_in(game: GameState) -> String:
	var pools := { "bullets": game.bullets, "lasers": game.lasers, "enemies": game.enemies, "shots": game.shots, "items": game.items,
			"areas": game.enemies.areas, "walls": game.enemies.terrain, "fades": game.bullets.fades }
	var left := PackedStringArray()
	for name in pools:
		var count: int = pools[name].is_used.count(1)
		if count > 0:
			left.append("%d %s" % [count, name])
	return ", ".join(left)

# How many values each variable of the game holds
func size_of(game: GameState) -> Dictionary:
	var sizes := {}
	var all := game.parts()
	for k in all.size():
		for name in GameState.state_names(all[k]):
			var value: Variant = all[k].get(name)
			if typeof(value) >= TYPE_ARRAY or typeof(value) == TYPE_DICTIONARY:
				sizes["%s.%s" % [all[k].get_script().get_global_name(), name]] = value.size()
	return sizes
