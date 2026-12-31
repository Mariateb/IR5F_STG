extends "res://tests/test_group.gd"
# Replays:
#   replays        a game recorded, saved, read again and watched is the same
#                  one, in C++ and in GDScript
#   replay_files   a file nobody should trust is refused, what has changed is
#                  said, and the scenes save and watch
#
#   --seeds 5000 --first-seed 1234   which damages of a file

const Damage := preload("res://tests/damage_tests.gd")
const STAGE := "res://ecl/stages/wooden_bridge.ir5f"   # one of ecl/: only those have replays
const CARD := "res://ecl/cards/%s"
const STAGE_FRAMES := 5000    # at most, of each stage
const CARD_FRAMES := 1500
const SEEDS := 1500           # damaged files, without --seeds
const LETTERS := "0123456789-.,:x \"{}[]\\/#eantrufls\n"

var listener := Damage.Listener.new()
var saved := PackedStringArray()   # files this made in the player's folder: only these are deleted

func test_replays(cards: PackedStringArray) -> void:
	OS.add_logger(listener)
	round_trips(cards)
	check_errors("a good replay")
	clean_up()

func test_replay_files(_cards: PackedStringArray) -> void:
	OS.add_logger(listener)
	refuse_files()
	check_errors("the wrong files")
	tell_changes()
	stop_when_different()
	break_files()
	check_errors("the changes")
	await use_scenes()
	check_errors("the scenes")
	clean_up()

# Not even an error in the output
func check_errors(what: String) -> void:
	if listener.ours.size() + listener.internal.size() > 0:
		fail("replays: an error in %s: %s" % [what, (listener.ours + listener.internal)[0]])
	listener.forget()

func clean_up() -> void:
	OS.remove_logger(listener)
	for path in saved:
		DirAccess.remove_absolute(path)
	ECLScripts.clear()

# ---------------------------------------------------------------------------
# The same game
# ---------------------------------------------------------------------------

func stage_replay(path: String, section := "") -> Replay:
	var replay := Replay.new()
	replay.script_path = path
	replay.section = section
	replay.random_seed = -4611686018427387905   # more than JSON's numbers can hold
	replay.level = 2
	replay.shot_type = 1
	return replay

func card_replay(path: String) -> Replay:
	var replay := Replay.new()
	replay.script_path = path
	replay.is_card = true
	replay.power = PlayerState.MAX_POWER
	replay.infinite_lives = true
	return replay

# Plays it with scripted buttons, and saves it. The game, null if it can't
func record(replay: Replay, how_long: int) -> GameState:
	var random := GameState.new(replay.random_seed).enemies.rng_state   # first: make_game forgets what it read
	var game := replay.make_game()
	var p := game.player
	if game.enemies.level != replay.level or p.character.shot_index != replay.shot_type or p.infinite_lives != replay.infinite_lives \
			or p.never_hit != replay.never_hit or (replay.power != -1 and p.power != replay.power) or game.enemies.rng_state != random:
		fail("replays: %s doesn't start with its settings" % replay.script_path)
	if not replay.start_script(game):
		fail("replays: %s doesn't start" % replay.script_path)
		return null
	for n in how_long:
		var input: int = Scenario.scripted_input(n)
		game.step(input)
		replay.add(input, game)
		if not replay.is_card and game.enemies.stage_finished():
			break
	return game

func save(replay: Replay, game: GameState) -> Replay:
	var path := replay.save(game)
	if path == "":
		fail("replays: %s isn't saved: %s" % [replay.script_path, replay.error])
		return Replay.refuse("")
	saved.append(path)
	return Replay.load_file(path)

# Watches it to the end. "" or what went wrong
func watch(replay: Replay, use_core := true) -> String:
	if replay.error != "":
		return replay.error
	var game := replay.make_game()
	game.bullets.use_core = use_core and BulletManager.HAS_CORE
	game.lasers.use_core = game.bullets.use_core
	if not replay.start_script(game):
		return "it doesn't start"
	if not replay.list_changes().is_empty():
		return "something has changed: %s" % replay.list_changes()
	replay.rewind()
	while not replay.is_over():
		game.step(replay.next_input())
		if not replay.check(game):
			return "another game at frame %d" % replay.watched
	return "" if game.state_hash() == replay.end_hash else "another end"

func round_trips(cards: PackedStringArray) -> void:
	var all := []
	for path in stage_files():
		all.append([stage_replay(path), frames(STAGE_FRAMES)])
	all.append([stage_replay(STAGE, "boss"), CARD_FRAMES])
	all.append([card_replay(CARD % cards[0]), CARD_FRAMES])
	all.append([card_replay("res://ecl/packs/petals#" + StgCompiler.pack_classes("petals", StgLibrary.PATTERNS)[0]), CARD_FRAMES])
	var behind := card_replay(CARD % cards[1])
	behind.show_stage = "res://ecl/stages/great_hall.ir5f"
	behind.infinite_lives = false
	behind.never_hit = true
	behind.level = 3
	all.append([behind, CARD_FRAMES])
	var total := 0
	for one in all:
		var replay: Replay = one[0]
		var game := record(replay, one[1])
		if game == null:
			continue
		var read := replay
		total += replay.frames
		if Replay.is_allowed(replay.script_path):
			read = save(replay, game)
			compare(replay, read)
		else:   # tests/stages: watched, without a file
			replay.files = Replay.list_used()
			replay.close(game)
		if not saved.is_empty() and FileAccess.get_file_as_bytes(saved[-1]).size() > 20000:
			fail("replays: the file of %s is big: %d bytes" % [replay.script_path, FileAccess.get_file_as_bytes(saved[-1]).size()])
		for use_core in [true, false]:
			var problem := watch(read, use_core)
			if problem != "":
				fail("replays: %s in %s: %s" % [replay.script_path, "C++" if use_core else "GDScript", problem])
	print("  ok %d replays, watched twice: %d frames" % [all.size(), total])
	# Saved in the middle, then again later: both are fine
	var twice := card_replay(CARD % cards[0])
	var going := record(twice, 700)
	var middle := save(twice, going)
	for n in 100:
		going.step(PlayerState.IN_LEFT)
		twice.add(PlayerState.IN_LEFT, going)
	twice.close(going)
	for n in 50:   # after its end: not in it
		going.step(PlayerState.IN_UP)
		twice.add(PlayerState.IN_UP, going)
	for one in [middle, save(twice, going)]:
		if watch(one) != "":
			fail("replays: saved twice: " + watch(one))
	if middle.frames != 700 or twice.frames != 800:
		fail("replays: saved twice: %d then %d frames" % [middle.frames, twice.frames])
	if saved[0] == saved[-1] or not saved[-1] in Replay.list_files():
		fail("replays: the last one isn't in the list")

# Everything that's in the file comes back
func compare(written: Replay, read: Replay) -> void:
	for name in ["error", "script_path", "is_card", "section", "show_stage", "random_seed", "level", "character", "shot_type", "power",
			"infinite_lives", "never_hit", "buttons", "lengths", "frames", "hashes", "end_hash", "score", "engine", "date", "files"]:
		if written.get(name) != read.get(name):
			fail("replays: %s: %s was %s, it's %s once read" % [written.script_path, name, written.get(name), read.get(name)])

# ---------------------------------------------------------------------------
# What a file may say
# ---------------------------------------------------------------------------

# A short good one, as its JSON
func sample() -> Dictionary:
	var replay := card_replay(CARD % runner.card_files()[0])
	var game := record(replay, Replay.HASH_EVERY + 20)
	replay.note_end(game)
	replay.files = Replay.list_used()
	replay.date = "2026-01-01 \u00e9\u4e16\U01F338"
	return JSON.parse_string(replay.to_text())

func refuse_files() -> void:
	var good := sample()
	var read := Replay.from_text(JSON.stringify(good))
	if read.error != "" or read.date != "2026-01-01 \u00e9\u4e16\U01F338":
		fail("replays: the sample isn't read: %s" % read.error)
	var bad := {
		"script": ["user://a.ir5f", "C:/a.ir5f", "res://project.godot", "res://ecl/../project.ir5f", "res://ecl/cards/../../a.ir5f", "res://ecl//a.ir5f",
			"res://ecl/cards/a.gd", "res://ecl\\a.ir5f", "res://tests/cards/stress_test.txt", "res://eclipse/a.ir5f", "res://ecl/cards/nothing.ir5f", "",
			"res://ecl/packs/petals#A#B", "res://ecl/packs/petals#A;B", "res://ecl/cards#A", "res://ecl/packs/nothing#A", "res://ecl/packs/../packs/petals#A", 3, null],
		"show_stage": ["user://a.ir5f", "res://ecl/stages/nothing.ir5f", 0],
		"character": ["../ecl", "nobody", "", "res://character/reimu", null],
		"shot_type": [-1, 1000, 0.5, "0"], "level": [-1, 4, true], "power": [-2, 401, 1e300],
		"seed": [5, "", "0x10", "99999999999999999999", "9223372036854775808", "-9223372036854775809", "-0", "007", "-", "1.5", "+5", " 5"], "score": ["-", {}],
		"is_card": [0, "true", null], "infinite_lives": [1], "never_hit": [[]],
		"frames": [0, -1, 621, 619, 1e18, "620"],
		"buttons": ["", "0x0", "0x619", "0x621", "0", "0x620x1", "-1x620", "512x620", "0x620 ", "0x-1 0x621", "0x+620", "999999999999x620", 5, []],
		"hashes": [[], [1, 2], [-1], [4294967296], ["1"], [1.5], {}, null],
		"end_hash": [-1, 4294967296, "1"], "files": [[], { "a": 1 }, { "a\n": "b" }, null],
		"section": ["a\nb", 5, "a".repeat(201)], "engine": [2, null], "date": ["\u0007"],
		"format": [0, 2, "1", null, -1],
	}
	for path in bad.script.slice(0, -2):   # the path alone is refused, whatever is there
		if Replay.is_allowed(path) and not "nothing" in path:
			fail("replays: it may play %s" % path)
	var count := 0
	for key in bad:
		for value in bad[key] + [Replay]:   # Replay: without it at all
			var data := good.duplicate(true)
			if value is Object:
				data.erase(key)
			else:
				data[key] = value
			count += 1
			if Replay.from_text(JSON.stringify(data)).error == "":
				fail("replays: %s = %s is accepted" % [key, "nothing" if value is Object else value])
	for text in ["", "{}", "[]", "null", "5", "\"a\"", "{", "{\"format\":1}", "[".repeat(100000)]:
		count += 1
		if Replay.from_text(text).error == "":
			fail("replays: the text %s is accepted" % text.left(20))
	for bytes in [PackedByteArray(), PackedByteArray([0, 1, 2]), "é".to_utf8_buffer(), "{}".to_utf16_buffer()]:
		count += 1
		if Replay.from_bytes(bytes).error == "":
			fail("replays: the bytes %s are accepted" % bytes)
	if Replay.load_file("user://replays/nothing.ir5r").error == "":
		fail("replays: a file that isn't there is accepted")
	# What can't be saved
	var outside := card_replay("res://tests/cards/stress_test.txt")
	if outside.save(record(outside, 5)) != "" or outside.error == "":
		fail("replays: a script out of ecl/ is saved")
	var empty := card_replay(good.script)
	if empty.save(empty.make_game()) != "" or empty.error == "":
		fail("replays: a game that wasn't played is saved")
	print("  ok %d wrong values refused" % count)

# What's different is said, and nothing else is
func tell_changes() -> void:
	var data := sample()
	data.engine = "0.0.9"
	var script: String = data.script
	data.files[script] = "0"
	data.files["res://ecl/cards/gone.ir5f"] = "0"
	data.files.erase("res://character/reimu.json")
	var replay := Replay.from_text(JSON.stringify(data))
	var game := replay.make_game()
	replay.start_script(game)
	var said := replay.list_changes()
	var expected := ["made with v0.0.9, this is v%s" % Replay.engine_version(), "%s has changed" % script.get_file(),
			"gone.ir5f isn't used anymore", "reimu.json is new"]
	if said.size() != expected.size() or not expected.all(func(line): return line in said):
		fail("replays: the changes are %s" % said)
	# The files of a stage, a character and a pack are all in it, with their line endings aside
	var used := Replay.list_used()
	for path in [script, "res://character/reimu.json", AssetList.PATH]:
		if not used.has(path):
			fail("replays: %s isn't in the files used" % path)
	if used.keys().filter(func(p): return p.begins_with("res://character/reimu/")).is_empty():
		fail("replays: the shot type isn't in the files used")
	ECLParser.load_ecl("res://ecl/packs/petals#" + StgCompiler.pack_classes("petals", StgLibrary.PATTERNS)[0])
	for file in ["pack.json", "patterns.ir5f", "bullets.ir5f"]:
		if not Replay.list_used().has("res://ecl/packs/petals/" + file):
			fail("replays: %s of the pack isn't in the files used" % file)
	ECLScripts.note_file("a", "1\r\n2\r\n")
	ECLScripts.note_file("b", "1\n2\n")
	if ECLScripts.read_files.a != ECLScripts.read_files.b:
		fail("replays: line endings change a file")
	print("  ok what has changed is said")

# It stops at the first hash that isn't the same
func stop_when_different() -> void:
	var data := sample()
	var good := Replay.from_text(JSON.stringify(data))
	if watch(good) != "":
		fail("replays: the sample: " + watch(good))
	var other: Dictionary = data.duplicate(true)
	other.seed = "2"
	other.buttons = "%dx%d" % [PlayerState.IN_UP, data.frames]
	var ends := { "another game at frame 600": other }
	var score: Dictionary = data.duplicate(true)
	score.score = str(score.score.to_int() + 1)
	ends["another game at frame 620"] = score
	for expected in ends:
		var problem := watch(Replay.from_text(JSON.stringify(ends[expected])))
		if problem != expected:
			fail("replays: \"%s\" instead of \"%s\"" % [problem, expected])
	print("  ok a different game stops")

# Files damaged at random: refused, or they still make sense
func break_files() -> void:
	var text := Replay.only_ascii(JSON.stringify(sample(), "\t", false))
	var first: int = runner.number_after("--first-seed", 1)
	var count: int = runner.number_after("--seeds", frames(SEEDS))
	var refused := 0
	for s in range(first, first + count):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var bytes := text.to_ascii_buffer()
		for k in rng.randi() % 3 + 1:
			var at := rng.randi() % bytes.size()
			match rng.randi() % 6:
				0, 1: bytes[at] = LETTERS.unicode_at(rng.randi() % LETTERS.length())
				2: bytes[at] = rng.randi() % 256
				3: bytes = bytes.slice(0, at) + bytes.slice(mini(at + rng.randi() % 40, bytes.size()))
				4: bytes = bytes.slice(0, at) + bytes.slice(maxi(at - rng.randi() % 40, 0))
				5:
					if rng.randi() % 4 == 0:
						bytes = bytes.slice(0, maxi(at, 1))
		listener.forget()
		var replay := Replay.from_bytes(bytes)
		if replay.error != "":
			refused += 1
		elif not Replay.is_allowed(replay.script_path):
			fail("replays: seed %d: it may play %s" % [s, replay.script_path])
		else:
			replay.list_changes()
			while not replay.is_over():
				replay.next_input()
		if listener.internal.size() + listener.ours.size() > 0:
			fail("replays: seed %d: %s" % [s, (listener.internal + listener.ours)[0]])
			return
	if refused < count / 2:
		fail("replays: only %d damaged files of %d are refused" % [refused, count])
	print("  ok %d damaged files from seed %d: %d refused" % [count, first, refused])

# ---------------------------------------------------------------------------
# The scenes
# ---------------------------------------------------------------------------

func wait_frames(count: int) -> void:
	for k in count:
		await runner.physics_frame
	await runner.process_frame

func open(scene: String) -> Node:
	runner.change_scene_to_file(scene)
	await wait_frames(3)
	return runner.current_scene

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	runner.current_scene._unhandled_input(event)

# Watches a file in the stage player, to its end. "" or what went wrong
func watch_in_scene(path: String) -> String:
	StagePlayer.chosen_replay = path
	var player: StagePlayer = await open("res://scenes/stage_player.tscn")
	if player.is_asking or player.failed:
		return player.note.text
	Input.action_press("p1_focus")
	for k in 40:
		if player.is_over():
			break
		await wait_frames(10)
	Input.action_release("p1_focus")
	if player.note.visible or not player.is_over() or not player.end_screen.visible:
		return "it ends at %d of %d: %s" % [player.replay.watched, player.replay.frames, player.note.text]
	return "" if player.game.state_hash() == player.replay.end_hash else "another end"

func use_scenes() -> void:
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = STAGE
	var stage: StagePlayer = await open("res://scenes/stage_player.tscn")
	press(KEY_S)
	if stage.note.visible:
		fail("replays: S saves a stage that isn't paused")
	Input.action_press("p1_right")
	await wait_frames(100)
	Input.action_release("p1_right")
	stage.toggle_pause()
	press(KEY_S)
	if not stage.note.text.begins_with("Saved: "):
		fail("replays: S in a paused stage: '%s'" % stage.note.text)
		return
	saved.append("%s/%s.%s" % [Replay.FOLDER, stage.note.text.trim_prefix("Saved: "), Replay.EXTENSION])
	var x := stage.game.player.x_pos
	var problem: String = await watch_in_scene(saved[-1])
	if problem != "" or runner.current_scene.game.player.x_pos != x or x == PlayerState.new().x_pos:
		fail("replays: a stage saved with S: %s" % problem)

	StagePlayer.chosen_replay = ""
	SpellTest.chosen_card = CARD % runner.card_files()[0]
	var test: SpellTest = await open("res://scenes/spell_test.tscn")
	await wait_frames(60)
	press(KEY_F6)    # the same game: it goes on
	if test.game.frame < 60:
		fail("replays: F6 restarts the card")
	press(KEY_F7)    # another one
	if test.game.frame != 0 or test.replay.frames != 0 or test.replay.level != 1:
		fail("replays: F7 doesn't start another recording")
	await wait_frames(20)
	press(KEY_F10)
	if test.game.frame != 0 or test.replay.frames != 0 or not test.replay.never_hit or not test.game.player.never_hit:
		fail("replays: F10 doesn't start another recording")
	await wait_frames(80)
	press(KEY_S)
	if not test.saved.begins_with("replay saved: "):
		fail("replays: S in the spell test: '%s'" % test.saved)
		return
	saved.append("%s/%s.%s" % [Replay.FOLDER, test.saved.trim_prefix("replay saved: "), Replay.EXTENSION])
	problem = await watch_in_scene(saved[-1])
	if problem != "":
		fail("replays: a card saved with S: " + problem)

	# Changed: it asks first, then it stops where it's different
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(saved[-1]))
	data.engine = "0.0.9"
	data.end_hash = 1
	var changed := Replay.FOLDER + "/a test.ir5r"
	FileAccess.open(changed, FileAccess.WRITE).store_string(JSON.stringify(data))
	saved.append(changed)
	StagePlayer.chosen_replay = changed
	var player: StagePlayer = await open("res://scenes/stage_player.tscn")
	await wait_frames(20)
	if not player.is_asking or player.game.frame != 0 or not player.note.text.contains("made with v0.0.9"):
		fail("replays: a changed one doesn't ask first: '%s'" % player.note.text)
	press(KEY_Z)
	for k in 30:
		await wait_frames(5)
	if not player.is_over() or not player.note.text.contains("It stops here") or player.game.frame != data.frames:
		fail("replays: a different one doesn't stop: '%s'" % player.note.text)

	# The menu opens on it. A damaged one doesn't start
	FileAccess.open(changed, FileAccess.WRITE).store_string("{ \"format\": 1 }")
	var menu := await open("res://scenes/menu.tscn")
	if menu.current != menu.Page.REPLAYS or menu.scripts[menu.list.chosen] != changed:
		fail("replays: the menu isn't on the replay it comes from")
	menu.start_chosen()
	await wait_frames(3)
	if runner.current_scene != menu or menu.read_replay(changed).error == "":
		fail("replays: the menu starts a damaged replay")
	menu.list.choose(menu.scripts.find(saved[-2]))
	menu.start_chosen()
	await wait_frames(3)
	if not runner.current_scene is StagePlayer or not runner.current_scene.is_watching:
		fail("replays: the menu doesn't start a replay")
	runner.current_scene.free()
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = ""
	SpellTest.chosen_card = ""
	print("  ok saved and watched in the scenes")
