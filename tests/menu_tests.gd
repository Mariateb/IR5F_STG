extends "res://tests/test_group.gd"
# The menu and what surrounds a game (group "menus"): the actions are pressed
# as a player does, and the pages, the games and the files are looked at.

const Damage := preload("res://tests/damage_tests.gd")
const MENU := "res://scenes/menu.tscn"
const STAGE := "res://ecl/stages/lantern_road.ir5f"
const SETTINGS := "user://menu_tests_settings.json"   # not the player's

var listener := Damage.Listener.new()
var saved := PackedStringArray()   # replays this made: only these are deleted

func test_menus(_cards: PackedStringArray) -> void:
	OS.add_logger(listener)
	SetupPage.settings_path = SETTINGS
	await use_list()
	await use_files()
	check_errors("the files")
	await choose_setup()
	check_errors("the setup page")
	await refuse_character()
	await use_pause()
	await pause_replay()
	check_errors("the pause menu")
	OS.remove_logger(listener)
	clean_up()
	if runner.failures.is_empty():
		print("  ok lists, settings, the setup page and the pause menu")

func check_errors(what: String) -> void:
	if listener.ours.size() + listener.internal.size() > 0:
		fail("menus: an error in %s: %s" % [what, (listener.ours + listener.internal)[0]])
	listener.forget()

func clean_up() -> void:
	SetupPage.settings_path = SetupPage.SETTINGS
	StagePlayer.chosen_stage = ""
	StagePlayer.chosen_start = {}
	StagePlayer.chosen_replay = ""
	for path in saved + PackedStringArray([SETTINGS, SETTINGS + ".new"]):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	ECLScripts.clear()

func expect(what: String, found: Variant, wanted: Variant) -> void:
	if found != wanted:
		fail("menus: %s: %s, not %s" % [what, found, wanted])

# ---------------------------------------------------------------------------
# Pressing
# ---------------------------------------------------------------------------

func wait_frames(count: int) -> void:
	for k in count:
		await runner.process_frame

# Presses an action for a frame
func tap(action: String) -> void:
	await runner.process_frame
	Input.action_press(action)
	await runner.process_frame
	Input.action_release(action)
	await runner.process_frame

func open(scene: String) -> Node:
	runner.change_scene_to_file(scene)
	await wait_frames(3)
	return runner.current_scene

# ---------------------------------------------------------------------------
# The list
# ---------------------------------------------------------------------------

func use_list() -> void:
	var list := MenuList.new()
	runner.root.add_child(list)
	list.show_rows(3, func(k): return [str(k), ""])
	for case in [["p1_up", 2, MenuList.Pressed.NOTHING], ["p1_down", 0, MenuList.Pressed.NOTHING], ["p1_down", 1, MenuList.Pressed.NOTHING],
			["p1_left", 1, MenuList.Pressed.LEFT], ["p1_right", 1, MenuList.Pressed.RIGHT], ["p1_shoot", 1, MenuList.Pressed.PICK],
			["ui_accept", 1, MenuList.Pressed.PICK], ["p1_bomb", 1, MenuList.Pressed.BACK], ["ui_cancel", 1, MenuList.Pressed.BACK]]:
		await runner.process_frame
		Input.action_press(case[0])
		var pressed := list.read_keys()
		expect("%s in a list" % case[0], [list.chosen, pressed], [case[1], case[2]])
		await runner.process_frame
		expect("%s held in a list" % case[0], list.read_keys(), MenuList.Pressed.NOTHING)
		Input.action_release(case[0])
	list.show_rows(0, func(_k): return ["", ""])   # nothing to choose from
	list.choose(1)
	expect("an empty list", list.chosen, 0)
	expect("a long text", [MenuList.cut("abcdef", 6), MenuList.cut("abcdefg", 6)], ["abcdef", "abc..."])
	list.queue_free()

# ---------------------------------------------------------------------------
# The files
# ---------------------------------------------------------------------------

func write_text(text: String) -> void:
	var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
	file.store_string(text)
	file.close()

# What the setup page starts with
func setup_values() -> Array:
	var page := SetupPage.new()
	runner.root.add_child(page)
	page.open(STAGE)
	var values := [page.level, page.ids[page.character], page.shot_type]
	page.free()
	return values

func use_files() -> void:
	var usual := [1, "reimu", 0]
	expect("no settings", setup_values(), usual)
	for case in [
			['{"level": 3, "character": "reimu", "shot_type": 1}', [3, "reimu", 1]],
			['{"level": 0}', [0, "reimu", 0]],
			['{"level": 4, "character": "reimu", "shot_type": 2}', usual],
			['{"level": -1, "character": "reimu", "shot_type": -1}', usual],
			['{"level": 2.5, "character": "reimu", "shot_type": 0.5}', usual],
			['{"level": "3", "character": 5, "shot_type": []}', usual],
			['{"level": null, "character": null, "shot_type": null}', usual],
			['{"level": 1e300, "character": "reimu", "shot_type": 1e300}', usual],
			['{"level": 2, "character": "nobody", "shot_type": 1}', [2, "reimu", 0]],
			['{"level": 2, "character": "../reimu", "shot_type": 1}', [2, "reimu", 0]],
			["", usual], ["{", usual], ["[1, 2]", usual], ["3", usual], ['{"level": 2, "x": "é"}', usual]]:
		write_text(case[0])
		expect("settings %s" % case[0], setup_values(), case[1])
	write_text('{"level": 2, "x": "%s"}' % "a".repeat(SavedFile.MAX_BYTES))
	expect("huge settings", setup_values(), usual)
	# Written, and read again
	var data := { "a": 1, "b": "é \"q\" \\", "c": [1, 2] }
	expect("a file", [SavedFile.write(SETTINGS, data), SavedFile.read(SETTINGS)], [true, { "a": 1.0, "b": "é \"q\" \\", "c": [1.0, 2.0] }])
	expect("over the old one", [SavedFile.write(SETTINGS, { "d": 1 }), SavedFile.read(SETTINGS)], [true, { "d": 1.0 }])
	expect("what's left behind", FileAccess.file_exists(SETTINGS + ".new"), false)
	expect("a file nowhere", SavedFile.write("user://no_such_folder/x.json", data), false)

# ---------------------------------------------------------------------------
# The setup page
# ---------------------------------------------------------------------------

# From the first page to a game, by the keys, and back
func choose_setup() -> void:
	write_text('{"other": 7}')
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = ""
	SpellTest.chosen_card = ""
	var menu := await open(MENU)
	await tap("p1_shoot")
	expect("Stages opens", menu.current, menu.Page.STAGES)
	menu.list.choose(menu.scripts.find(STAGE))
	await tap("p1_shoot")
	var setup: SetupPage = menu.setup
	expect("a stage opens its page", [menu.current, setup.stage, setup.visible, menu.list.visible], [menu.Page.SETUP, STAGE, true, false])
	expect("the page is on Start", setup.rows[setup.list.chosen], SetupPage.Row.START)
	await tap("p1_right")
	expect("Start has nothing to change", [setup.level, setup.shot_type], [1, 0])
	await tap("p1_down")   # around, to the difficulty
	var levels := []
	for k in 4:
		await tap("p1_right")
		levels.append(setup.level)
	await tap("p1_left")
	expect("the difficulties", [levels, setup.level, setup.row_text(0)], [[2, 3, 0, 1], 0, ["Difficulty", "< EASY >"]])
	await tap("p1_left")
	await tap("p1_down")
	await tap("p1_down")
	await tap("p1_left")
	expect("the shot types", [setup.shot_type, setup.row_text(1), setup.row_text(2)], [1, ["Character", "< Reimu Hakurei >"], ["Shot type", "< Spread Talisman >"]])
	await tap("p1_bomb")
	expect("back to the list", [menu.current, menu.scripts[menu.list.chosen], menu.list.visible, setup.visible], [menu.Page.STAGES, STAGE, true, false])
	await tap("p1_shoot")
	expect("the choices are kept", [setup.level, setup.shot_type], [3, 1])
	await tap("p1_shoot")
	await wait_frames(3)
	for title in ["the stage", "the stage again"]:
		var player := runner.current_scene as StagePlayer
		if player == null:
			fail("menus: %s doesn't start" % title)
			return
		expect(title, [player.stage_path, player.game.enemies.level, player.game.player.character.shot_index, player.replay.level, player.replay.shot_type, player.failed], [STAGE, 3, 1, 3, 1, false])
		runner.reload_current_scene()
		await wait_frames(3)
	var saved := SavedFile.read(SETTINGS)
	expect("the file", saved, { "other": 7.0, "level": 3.0, "character": "reimu", "shot_type": 1.0 })
	menu = await open(MENU)
	expect("the menu is back on the stage", [menu.current, menu.scripts[menu.list.chosen]], [menu.Page.STAGES, STAGE])
	await tap("p1_bomb")
	await tap("p1_bomb")   # nothing to go back to
	expect("the first page", [menu.current, menu.list.chosen, menu.list.count], [menu.Page.FIRST, 0, 3])

# A character whose file is wrong is shown, but doesn't play
func refuse_character() -> void:
	write_text("{ not json")
	var broken := Character.load_file(SETTINGS)
	expect("its mistake", [broken.error.contains(SETTINGS), broken.error.contains("line 1"), Character.load_file("user://nobody.json").error, Character.load_id("reimu").error], [true, true, "no file user://nobody.json", ""])
	write_text("[]")
	expect("not an object", Character.load_file(SETTINGS).error != "", true)
	var page := SetupPage.new()
	runner.root.add_child(page)
	page.open(STAGE)
	page.ids = PackedStringArray(["broken", "reimu"])
	page.characters["broken"] = broken
	page.character = 1
	page.shot_type = 1
	var starts := []
	page.started.connect(func(start): starts.append(start))
	page.list.choose(SetupPage.Row.CHARACTER)
	page.change(1)
	expect("a broken character", [page.ids[page.character], page.shot_type, page.row_text(1)[1], page.row_text(2)[1]], ["broken", 0, "< broken >", "< Default >"])
	page.start()
	expect("it doesn't start", starts, [])
	page.change(1)
	page.start()
	expect("the other one does", starts, [{ "level": 1, "character": "reimu", "shot_type": 0 }])
	page.free()
	listener.forget()   # the character's mistakes, on purpose

# ---------------------------------------------------------------------------
# The pause menu
# ---------------------------------------------------------------------------

const PLAYER := "res://scenes/stage_player.tscn"

func wait_steps(count: int) -> void:
	for k in count:
		await runner.physics_frame
	await runner.process_frame

# Sends a key as the keyboard does: the actions and the scene both see it
func send_key(key: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap_key(key: Key) -> void:
	await runner.process_frame
	send_key(key)
	await runner.process_frame
	send_key(key, false)
	await runner.process_frame

# The rows of the pause menu
func rows_of(player: StagePlayer) -> Array:
	return range(player.pause_list.count).map(func(k): return player.pause_list.row.call(k)[0])

# The buttons of each frame
func inputs_of(replay: Replay) -> Array:
	var inputs := []
	for k in replay.buttons.size():
		for j in replay.lengths[k]:
			inputs.append(replay.buttons[k])
	return inputs

# The buttons the replay has seen in its last frames, together
func seen_since(player: StagePlayer, frame: int) -> int:
	var all := 0
	for input in inputs_of(player.replay).slice(frame):
		all |= input
	return all

func use_pause() -> void:
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = STAGE
	StagePlayer.chosen_start = {}
	var player: StagePlayer = await open(PLAYER)
	await wait_steps(20)
	# Every key opens it, and closes it
	for key in [KEY_ESCAPE, KEY_F8, KEY_F]:
		await tap_key(key)
		var frame := player.game.frame
		await wait_steps(5)
		expect("%s pauses" % OS.get_keycode_string(key), [player.paused, player.pause_veil.visible, player.game.frame, rows_of(player), player.pause_list.chosen],
				[true, true, frame, ["Resume", "Restart", "Save replay", "Quit to menu"], 0])
		await tap("p1_down")
		await tap_key(key)
		await wait_steps(5)
		expect("%s goes on" % OS.get_keycode_string(key), [player.paused, player.pause_veil.visible, player.game.frame > frame], [false, false, true])
	# The button that chooses, still held: the game doesn't see it. Another one, it does
	for case in [["p1_shoot", PlayerState.IN_SHOT], ["p1_bomb", PlayerState.IN_BOMB]]:
		await tap_key(KEY_ESCAPE)
		var frame := player.replay.frames
		var bombs := player.game.player.bombs_used
		await runner.process_frame
		Input.action_press(case[0])
		Input.action_press("p1_left")
		await wait_steps(12)
		expect("%s goes on, held" % case[0], [player.paused, player.replay.frames > frame + 5, seen_since(player, frame), player.game.player.bombs_used], [false, true, PlayerState.IN_LEFT, bombs])
		Input.action_release(case[0])
		await wait_steps(3)
		frame = player.replay.frames
		Input.action_press(case[0])
		await wait_steps(5)
		expect("%s pressed again" % case[0], seen_since(player, frame) & case[1], case[1])
		Input.action_release(case[0])
		Input.action_release("p1_left")
	# Shoot held all along, and Esc: it goes on shooting
	Input.action_press("p1_shoot")
	await wait_steps(3)
	await tap_key(KEY_ESCAPE)
	var before := player.replay.frames
	await tap_key(KEY_ESCAPE)
	await wait_steps(5)
	expect("shooting through a pause", [player.paused, inputs_of(player.replay)[before] & PlayerState.IN_SHOT], [false, PlayerState.IN_SHOT])
	Input.action_release("p1_shoot")
	await save_by(player, func(): await tap("p1_down"); await tap("p1_down"); await tap("p1_shoot"))
	await save_by(player, func(): await tap_key(KEY_S))
	# Restart, by the list and by R; quit, by the list and by Q
	for keys in [["p1_down", "p1_shoot"], [KEY_R]]:
		player = runner.current_scene
		await wait_steps(20)
		await restart_by(player, keys)
	for keys in [["p1_up", "p1_shoot"], [KEY_Q]]:
		player = await open(PLAYER)
		await wait_steps(5)
		await tap_key(KEY_ESCAPE)
		await press_all(keys)
		await wait_steps(3)
		if runner.current_scene is StagePlayer:
			fail("menus: %s doesn't quit" % [keys])
	# Not paused: these keys do nothing
	player = await open(PLAYER)
	for key in [KEY_R, KEY_S, KEY_Q]:
		await tap_key(key)
	await wait_steps(3)
	expect("the keys, not paused", [runner.current_scene == player, player.note.visible], [true, false])
	# A stage that can't be played has nothing to save
	player.failed = true
	await tap_key(KEY_ESCAPE)
	expect("a failed one", rows_of(player), ["Resume", "Restart", "Quit to menu"])
	await tap_key(KEY_S)
	expect("S on a failed one", player.note.visible, false)

func press_all(keys: Array) -> void:
	for key in keys:
		if key is String:
			await tap(key)
		else:
			await tap_key(key)

func save_by(player: StagePlayer, choose: Callable) -> void:
	await tap_key(KEY_ESCAPE)
	await choose.call()
	expect("a replay is saved", [player.paused, player.note.visible, player.note.text.begins_with("Saved: ")], [true, true, true])
	saved.append("%s/%s.%s" % [Replay.FOLDER, player.note.text.trim_prefix("Saved: "), Replay.EXTENSION])
	expect("its file", Replay.load_file(saved[-1]).frames, player.replay.frames)
	await tap_key(KEY_ESCAPE)
	expect("the note goes away", player.note.visible, false)

# The Z that restarts, still held, doesn't shoot
func restart_by(player: StagePlayer, keys: Array) -> void:
	await tap_key(KEY_ESCAPE)
	await press_all(keys.slice(0, -1))
	await runner.process_frame
	if keys[-1] is String:
		Input.action_press(keys[-1])
	else:
		send_key(keys[-1])
	await wait_steps(12)
	var again := runner.current_scene as StagePlayer
	if again == null or again == player:
		fail("menus: %s doesn't restart" % [keys])
	else:
		expect("%s restarts" % [keys], [again.paused, again.replay.frames > 0, again.replay.frames < 20, seen_since(again, 0)], [false, true, true, 0])
	if keys[-1] is String:
		Input.action_release(keys[-1])
	else:
		send_key(keys[-1], false)

func pause_replay() -> void:
	StagePlayer.chosen_replay = saved[0]
	var player: StagePlayer = await open(PLAYER)
	await wait_steps(10)
	await tap_key(KEY_ESCAPE)
	var frame := player.game.frame
	await wait_steps(5)
	expect("a replay pauses", [player.paused, player.game.frame, rows_of(player)], [true, frame, ["Resume", "Watch again", "Quit to menu"]])
	await tap_key(KEY_S)
	expect("nothing to save", player.note.visible, false)
	await tap("p1_shoot")
	await wait_steps(5)
	expect("it goes on", [player.paused, player.game.frame > frame, player.finished], [false, true, false])
	await tap_key(KEY_ESCAPE)
	await tap("p1_down")
	await tap("p1_shoot")
	await wait_steps(3)
	var again := runner.current_scene as StagePlayer
	expect("watch again", [again != null and again != player and again.is_watching, again != null and again.game.frame < 20], [true, true])
	runner.current_scene.free()
