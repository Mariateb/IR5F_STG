extends SceneTree
# How long the simulation takes, without a window. It gives numbers and never
# fails: they depend on the computer.
#
#   godot --headless -s tests/benchmark.gd
#   -- --only flood,stress      some of the scenes
#   -- --frames 600             how many frames are measured (300)
#   -- --opcodes                also: the instructions that take the most time
#
# Each scene is played up to its heavy moment, then measured twice from there:
# as it is (the frame's time), and with a clock around each part of the frame
# (the clocks take time too: the parts add up to a little more). Both must end
# in the same state, or the parts below don't follow GameState.step anymore.

const Scenario = preload("res://tests/scenario.gd")
const TimedGame = preload("res://tests/timed_game.gd")

# name: [script, frame it's measured from, section it starts from, difficulty]
const SCENES := {
	"flood": ["res://tests/stages/the_machine.ir5f", 420, "flood", 1],
	"stress": ["res://tests/cards/stress_test.txt", 2100, "", 1],
	"stress2": ["res://tests/cards/stress_test_2.ir5f", 3000, "", 1],
	"touching": ["res://tests/cards/many_touches.ir5f", 300, "", 1],
	"scripts": ["res://ecl/cards/17_rose_garden.ir5f", 1100, "", 3],
	"lasers": ["res://ecl/cards/12_ribbons.ir5f", 1100, "", 3],
}
const FRAMES := 300

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var only := value_after(args, "--only", ",".join(SCENES.keys())).split(",")
	var frames := int(value_after(args, "--frames", str(FRAMES)))
	print("BulletCore version %d, %d frames a scene, times in ms a frame" % [BulletManager.CORE_VERSION, frames])
	for name in SCENES:
		if name in only:
			measure(name, frames, "--opcodes" in args)
	quit()

func value_after(args: PackedStringArray, name: String, otherwise: String) -> String:
	var at := args.find(name)
	return args[at + 1] if at != -1 and at + 1 < args.size() else otherwise

# A game of a scene, that nothing can hit
func start(scene: Array, game: GameState) -> void:
	game.enemies.level = scene[3]
	game.player.never_hit = true
	if scene[0].contains("/stages/"):
		game.enemies.start_stage(scene[0])
		if scene[2] != "":
			game.skip_to(scene[2])
	else:
		var boss := game.enemies.spawn(Vector2i(192 * 256, -32 * 256), 100000, 0, 32 * 256, 0, true)
		game.enemies.set_ecl_script(boss, ECLParser.load_ecl(scene[0]))

func measure(name: String, frames: int, with_opcodes: bool) -> void:
	ECLScripts.clear()
	var game: GameState = Scenario.new(12345)
	start(SCENES[name], game)
	for k in SCENES[name][1]:
		game.step(0)
	var timed: GameState = TimedGame.new(12345)
	timed.restore(game.snapshot())
	timed.enemies.with_opcodes = with_opcodes

	var total := 0
	var worst := 0
	var bullets := 0
	for k in frames:
		var before := Time.get_ticks_usec()
		game.step(0)
		var time := Time.get_ticks_usec() - before
		total += time
		worst = maxi(worst, time)
		bullets += game.bullets.is_used.count(1)
	var slowest := {}
	var slowest_time := 0
	for k in frames:
		var so_far: Dictionary = timed.times.duplicate()
		var before := Time.get_ticks_usec()
		timed.step(0)
		var time := Time.get_ticks_usec() - before
		if time > slowest_time:
			slowest_time = time
			slowest = {}
			for part in timed.times:
				slowest[part] = timed.times[part] - so_far.get(part, 0)
	print("\n%-9s %6.2f  slowest %6.2f   %d bullets, %d lasers, %d enemies, snapshot %.1f MB" % [name, total / 1000.0 / frames, worst / 1000.0,
			bullets / frames, game.lasers.is_used.count(1), game.enemies.is_used.count(1), var_to_bytes(game.snapshot()).size() / 1000000.0])
	print_times("each frame", timed.times, frames, 0.01)
	print_times("the slowest", slowest, 1, 0.1)
	if with_opcodes:
		print_times("instructions", timed.enemies.opcode_times, frames, 0.05)
	var again: GameState = Scenario.new(12345)   # without the clocks, which aren't part of a game
	again.restore(timed.snapshot())
	if game.state_hash() != again.state_hash():
		print("   the timed game isn't the same: tests/timed_game.gd must follow GameState.step")

# The parts that take the most first; nothing under `least` ms
func print_times(what: String, times: Dictionary, frames: int, least: float) -> void:
	var names := times.keys()
	names.sort_custom(func(a, b): return times[a] > times[b])
	var line := PackedStringArray()
	for part in names:
		if times[part] / 1000.0 / frames >= least:
			line.append("%s %.2f" % [part, times[part] / 1000.0 / frames])
	print("   %s: %s" % [what, ", ".join(line)])
