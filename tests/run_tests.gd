extends SceneTree

# ---------------------------------------------------------------------------
# The test suite. Run it from the project folder:
#
#   godot --headless -s tests/run_tests.gd                   everything
#   godot --headless -s tests/run_tests.gd -- --quick        fewer frames (~4x faster)
#   godot --headless -s tests/run_tests.gd -- --update-golden
#        records the reference hashes again (after an intended change)
#   godot --headless -s tests/run_tests.gd -- --only golden,core
#        some tests only (names below)
#   godot --headless -s tests/run_tests.gd -- --need-core    fails without BulletCore
#        (its tests are skipped otherwise)
#   godot --headless -s tests/run_tests.gd -- --cards res://some/folder
#        the cards to test (default: CARDS_DIR)
#   godot --headless -s tests/run_tests.gd -- --cards-part 2/4
#        a quarter of the cards (tests/run_parallel.py runs everything side by side)
#
# Every card in the cards folder is played on a boss with a scripted player
# (tests/scenario.gd), and checked by:
#   compile    every card compiles
#   golden     the whole game state, every frame, matches the hashes recorded in
#              tests/golden/ (catches ANY change in how the game plays: run
#              --update-golden after a change you meant to make)
#   core       BulletCore (C++) and the GDScript simulation give the same state,
#              frame by frame
#   random     the same on scenes drawn at random (tests/random_tests.gd):
#              --seeds 5000 for more of them, --first-seed 1234 to start there
#   shots      the same for the player's shots: random ones, with everything they can do
#   heavy      the same with the pools full, on the cards made to be too much
#   draw       BulletCore and GDScript fill the same MultiMesh buffers
#   rollback   saving the game, playing on, restoring and replaying gives the
#              same frames again (GameState.snapshot / restore), twice from the
#              same snapshot
#   limits     the bullet pool never fills up, and cards that declare a maximum
#              stay under it. In a card:  // test: max_bullets 500
#   player     the player playing by the rules (shooting, getting hit, bombs,
#              items, score) with scripted buttons: C++ and GDScript bullets
#              give the same game, and a rollback replays the same frames
#   stages     every stage script in the stages folder (--stages to change)
#              compiles, moves the background, and replays the same after a
#              rollback (the background is part of the saved state)
#   card_types timeout cards (survive) and Last Words (shoot down, a hit dissolves them)
#   bomb       Fantasy Seal: its orbs speed up, hurt only by exploding, wait without an enemy
#   stg        the .ir5f language: every script in tests/stg works, a boss goes through
#              its attacks, mistakes get the right message
#   frames     the rules of "What happens in a frame", one by one
#              (tests/frame_tests.gd)
#   errors     the mistakes found while playing: each one says its file, its line
#              and its method (tests/error_tests.gd)
#   damaged    real scripts broken at random (tests/damage_tests.gd): the compiler
#              says what's wrong, or what's left plays (--seeds, --first-seed too)
#   absurd     every ECL instruction with numbers that make no sense (--seeds)
#   docs       every example of the documentation works, the editors' files are up to date
#   time_stop  stopped time: who moves and who doesn't, and that it goes on by itself
#   regressions  bugs that were fixed once (tests/regression_tests.gd)
#   long       100 restarts of the spell test and of a stage, then 10 minutes in one
#              go: memory is flat, and the pools end up empty (--minutes 60)
#   two_games  two games at once, and one after the other: neither changes the other
#   replays    a game saved in a file and watched again is the same (tests/replay_tests.gd)
#   replay_files  a damaged or changed one is refused or says so (--seeds too), and
#              the scenes save and watch
#   menus      the menu, the setup page and the files they keep (tests/menu_tests.gd)
#   look       the animated enemies and the effects: they start where they should, and
#              don't change the game (tests/look_tests.gd)
#   slow_motion  the game skips frames and stays the same, no key is lost, what's drawn is
#              in between (tests/speed_tests.gd)
#   ghosts     bullets and lasers that can't hit (tests/ghost_tests.gd)
#   planes     the surfaces of the background, and the corridor's sides (tests/plane_tests.gd)
#   objects    the objects of the background, the rows and scatters, and the sky (tests/object_tests.gd)
#   bends      the corridor bends and slopes (tests/bend_tests.gd)
#   title      the stage's title over the field (tests/title_tests.gd)
#   weather    mist, rain, snow, petals and fireflies (tests/weather_tests.gd)
#   scores     the best scores and the cards captured: what counts, damaged files
#
# Exits with code 1 if anything failed.
# ---------------------------------------------------------------------------

# The tests, in order -> the file they're in (tests/..._tests.gd)
const TESTS := {
	"compile": "engine", "golden": "engine", "core": "engine", "random": "random", "lasers": "engine", "shots": "engine", "heavy": "engine", "draw": "engine", "rollback": "engine",
	"limits": "engine", "player": "engine", "hitbox": "play", "boss": "play", "stages": "engine", "stg": "stg", "frames": "stg", "errors": "stg", "damaged": "damage", "absurd": "damage", "docs": "docs",
	"time_stop": "play", "card_types": "play", "bomb": "play", "regressions": "regression", "long": "long", "two_games": "pair", "replays": "replay", "replay_files": "replay", "menus": "menu", "scores": "menu", "look": "look", "slow_motion": "speed", "ghosts": "ghost", "planes": "plane", "objects": "object", "weather": "weather", "title": "title", "bends": "bend",
}

const CARDS_DIR := "res://ecl/cards"   # default cards folder (--cards to change)
const STAGES_DIR := "res://ecl/stages" # default stages folder (--stages to change)

const CodeCheck := preload("res://tests/code_check.gd")
var failures := PackedStringArray()
var quick := false
var cards_dir := CARDS_DIR
var stages_dir := STAGES_DIR

# Notes the errors of the engine and of GDScript itself (not push_error: some
# tests make mistakes on purpose): the test that made them fails
class ErrorCatcher extends Logger:
	var mutex := Mutex.new()
	var caught := PackedStringArray()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			mutex.lock()
			caught.append("%s (%s:%d)" % [rationale if rationale != "" else code, file, line])
			mutex.unlock()

# Runs the tests
func _init() -> void:
	var catcher := ErrorCatcher.new()
	OS.add_logger(catcher)
	var args := OS.get_cmdline_user_args()
	quick = "--quick" in args
	var c := args.find("--cards")
	if c != -1 and c + 1 < args.size():
		cards_dir = args[c + 1]
	var st := args.find("--stages")
	if st != -1 and st + 1 < args.size():
		stages_dir = args[st + 1]
	var only := PackedStringArray()
	var i := args.find("--only")
	if i != -1 and i + 1 < args.size():
		only = args[i + 1].split(",")
	var cards := card_files()
	print("%d cards in %s, BulletCore %s" % [cards.size(), cards_dir, "loaded" if BulletManager.HAS_CORE else "NOT loaded (core and draw tests skipped)"])

	if "--need-core" in args and not BulletManager.HAS_CORE:
		fail("BulletCore isn't loaded, or it's too old (--need-core)")

	Scores.path = "user://tests_scores.json"   # not the player's
	SetupPage.settings_path = "user://tests_settings.json"
	StgCompiler.shows_warnings = false   # the small scripts in here are full of unused things (see warning_tests.gd)
	var start := Time.get_ticks_msec()
	for test: String in TESTS:
		if not only.is_empty() and not test in only:
			continue
		var group: Object = self
		if test != "regressions":
			var script: GDScript = load("res://tests/%s_tests.gd" % TESTS[test])
			if script == null or not script.can_instantiate():
				fail("%s: tests/%s_tests.gd has mistakes (see above)" % [test, TESTS[test]])
				continue
			group = script.new(self)
		if test == "golden" and "--update-golden" in args:
			group.update_golden(cards)
			continue
		print("--- ", test)
		catcher.caught.clear()
		await play(group, test, cards)
		for error in catcher.caught.slice(0, 5):
			fail("%s: script error: %s" % [test, error])
		check_code(test)
	for file in [Scores.path, SetupPage.settings_path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)

	print("")
	if failures.is_empty():
		print("ALL TESTS PASSED (%.1f s)" % ((Time.get_ticks_msec() - start) / 1000.0))
		quit(0)
	else:
		for f in failures:
			print("FAILED: ", f)
		print("%d FAILURE(S)" % failures.size())
		quit(1)

# Plays one test. On its own: a mistake in the call stops this, not the others
func play(group: Object, test: String, cards: PackedStringArray) -> void:
	await group.call("test_" + test, cards)

var checked := 0   # scripts of ECLScripts whose code was checked

# Whatever a test compiled, its code is right (tests/code_check.gd)
func check_code(test: String) -> void:
	if ECLScripts.scripts.size() < checked:
		checked = 0   # they were forgotten: these are others
	for id in range(checked, ECLScripts.scripts.size()):
		var problem := CodeCheck.enemy_problems(id)
		if problem != "":
			fail("%s: wrong code in %s: %s" % [test, ECLScripts.script_paths[id], problem])
	checked = ECLScripts.scripts.size()

# The number after an option, or the usual one
func number_after(option: String, usual: int) -> int:
	var args := OS.get_cmdline_user_args()
	var at := args.find(option)
	return args[at + 1].to_int() if at != -1 and at + 1 < args.size() else usual

# Card files
func card_files() -> PackedStringArray:
	var files := PackedStringArray()
	for f in DirAccess.get_files_at(cards_dir):
		if ECLParser.is_script_file(f):
			files.append(f)
	files.sort()
	var args := OS.get_cmdline_user_args()
	var at := args.find("--cards-part")
	if at == -1 or at + 1 >= args.size():
		return files
	var part := args[at + 1].split("/")
	var some := PackedStringArray()
	for k in range(part[0].to_int() - 1, files.size(), part[1].to_int()):
		some.append(files[k])
	return some

# Number of frames (less with --quick)
func frames(full: int) -> int:
	return full / 4 if quick else full

# Records a failure
func fail(message: String) -> void:
	failures.append(message)
	print("  FAIL ", message)

# ---------------------------------------------------------------------------

# Bugs that were fixed once
func test_regressions(_cards: PackedStringArray) -> void:
	var problems: PackedStringArray = load("res://tests/regression_tests.gd").new().run()
	for problem in problems:
		fail("regressions: " + problem)
	if problems.is_empty():
		print("  ok")
