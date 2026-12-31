extends "res://tests/test_group.gd"
# The menu and what surrounds a game (groups "menus" and "scores"): the actions are pressed
# as a player does, and the pages, the games and the files are looked at.

const Damage := preload("res://tests/damage_tests.gd")
const MENU := "res://scenes/menu.tscn"
const STAGE := "res://ecl/stages/wooden_bridge.ir5f"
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
	await use_options()
	check_errors("the options")
	await use_pause()
	await pause_replay()
	check_errors("the pause menu")
	count_cards()
	check_errors("the cards")
	await end_stage()
	await end_replay()
	await use_continues()
	check_errors("the continues")
	await practise()
	await play_extra()
	check_errors("practice")
	await reach_sections()
	check_errors("the end screen")
	OS.remove_logger(listener)
	clean_up()
	if runner.failures.is_empty():
		print("  ok lists, settings, the setup page, the options, the pause menu, the end screen, practice")

func test_scores(_cards: PackedStringArray) -> void:
	OS.add_logger(listener)
	SetupPage.settings_path = SETTINGS
	read_scores()
	add_scores()
	check_errors("the scores")
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = STAGE
	StagePlayer.chosen_start = {}
	var player: StagePlayer = await open(PLAYER)
	await wait_steps(60)
	await save_by(player, func(): await tap_key(KEY_S))
	await keep_stage_scores()
	await keep_spell_scores()
	check_errors("the scores of a game")
	OS.remove_logger(listener)
	clean_up()
	if runner.failures.is_empty():
		print("  ok the file, what counts and what doesn't")

func check_errors(what: String) -> void:
	if listener.ours.size() + listener.internal.size() > 0:
		fail("menus: an error in %s: %s" % [what, (listener.ours + listener.internal)[0]])
	listener.forget()

func clean_up() -> void:
	Options.reset()
	SetupPage.settings_path = "user://tests_settings.json"
	StagePlayer.chosen_stage = ""
	StagePlayer.chosen_start = {}
	StagePlayer.chosen_replay = ""
	Scores.path = "user://tests_scores.json"
	for path in saved + PackedStringArray([SETTINGS, SETTINGS + ".new", SCORES, SCRIPT, aside(1), aside(2)]):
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
	expect("the rows", range(setup.rows.size()).map(func(k): return setup.row_text(k)), [["Difficulty", "< NORMAL >"], ["Character", "< Reimu Hakurei >"], ["Shot type", "< %s >" % setup.shot_types()[0]], ["Start from", "< the beginning >"], ["Start", ""]])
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
	expect("the first page", [menu.current, menu.list.chosen, menu.list.count], [menu.Page.FIRST, 0, 4])

# ---------------------------------------------------------------------------
# The options
# ---------------------------------------------------------------------------

func send_button(button: int) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if button >= Options.TRIGGER:
			event = InputEventJoypadMotion.new()
			event.axis = button - Options.TRIGGER
			event.axis_value = 1.0 if pressed else 0.0
		else:
			event = InputEventJoypadButton.new()
			event.button_index = button
			event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await wait_frames(2)

# The buttons (IN_*) held with a key, then with nothing. The page doesn't see it
func held_by(key: Key) -> int:
	runner.current_scene.set_process(false)
	send_key(key)
	var held := PlayerInput.read("p1_")
	send_key(key, false)
	expect("%s let go" % OS.get_keycode_string(key), PlayerInput.read("p1_"), 0)
	return held

func go_on() -> void:
	await wait_frames(2)
	runner.current_scene.set_process(true)

func bus_of(name: StringName) -> Array:
	var bus := AudioServer.get_bus_index(name)
	return [roundi(AudioServer.get_bus_volume_linear(bus) * 100), AudioServer.is_bus_mute(bus)]

func use_options() -> void:
	var usual_keys := Options.usual_keys.duplicate()
	expect("the usual keys", [usual_keys.size(), usual_keys.shoot, usual_keys.up], [9, KEY_Z, KEY_UP])
	# A file that makes no sense gives the usual ones
	var good := usual_keys.duplicate()
	good.shoot = KEY_SPACE
	for case in [[good, true], [{}, false], [[], false], [3, false], [good.merged({ "bomb": KEY_SPACE }, true), false], [good.merged({ "bomb": KEY_ESCAPE }, true), false],
			[good.merged({ "bomb": -4 }, true), false], [good.merged({ "bomb": 90.5 }, true), false], [good.merged({ "bomb": "X" }, true), false], [good.merged({ "bomb": 1e300 }, true), false]]:
		write_text(JSON.stringify({ "keys": case[0], "music": 11, "sounds": -1, "window": 721, "pad": { "shoot": 0 } }))
		Options.load_file()
		expect("keys %s" % [case[0]], [Options.keys == (good if case[1] else usual_keys), Options.music, Options.sounds, Options.window, Options.pad], [true, 10, 10, 720, Options.USUAL_PAD])
	Options.reset()
	write_text('{"level": 2}')
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = ""
	SpellTest.chosen_card = ""
	var menu := await open(MENU)
	await tap("p1_up")
	await tap("p1_shoot")
	var page: OptionsPage = menu.options
	expect("the options open", [menu.current, page.visible, menu.list.visible, page.row_text(0), page.row_text(2)], [menu.Page.OPTIONS, true, false, ["Music", "< 100 % >"], ["Window", "< 960 x 720 >"]])
	await tap("p1_right")
	expect("no louder than 100 %", [Options.music, bus_of(&"Music")], [10, [100, false]])
	for k in 5:
		await tap("p1_left")
	expect("half the music", [page.row_text(0)[1], bus_of(&"Music"), bus_of(&"Sounds")], ["< 50 % >", [25, false], [100, false]])
	await tap("p1_down")
	for k in 11:
		await tap("p1_left")
	expect("no sounds", [Options.sounds, bus_of(&"Sounds")[1], bus_of(&"Music")[1]], [0, true, false])
	await tap("p1_down")
	var windows := Options.list_windows()
	await tap("p1_right")
	expect("the window", [windows.back(), windows.has(720) or windows.size() == 2, Options.window in windows], [Options.FULLSCREEN, true, true])
	await tap("p1_down")
	await tap("p1_right")
	expect("the effects", [page.row_text(3), Options.effects, RenderSettings.shared.boss_circle, RenderSettings.shared.laser_glow], [["Effects", "< Few >"], RenderSettings.Effects.FEW, true, false])
	# Keys: a new one, one that's taken, ones that can't be, and Esc
	await tap("p1_down")
	await tap("p1_shoot")
	expect("the keys", [page.page, page.list.count, page.row_text(4)], [OptionsPage.Page.KEYS, 9, ["Shoot", "Z"]])
	page.list.choose(4)
	await tap("p1_shoot")
	expect("it waits", [page.waiting, page.row_text(4)], ["shoot", ["Shoot", "..."]])
	await tap_key(KEY_F5)
	await tap_key(KEY_ENTER)
	expect("keys it refuses", page.waiting, "shoot")
	await tap_key(KEY_SPACE)
	expect("a new key", [page.waiting, page.row_text(4), page.list.chosen, page.page], ["", ["Shoot", "Space"], 4, OptionsPage.Page.KEYS])
	await wait_frames(3)
	expect("what they press", [held_by(KEY_SPACE), held_by(KEY_Z), held_by(KEY_X)], [PlayerState.IN_SHOT, 0, PlayerState.IN_BOMB])
	await go_on()
	expect("the hints", Options.with_keys("{shoot}: play    {bomb}: back"), "Space: play    X: back")
	page.list.choose(6)
	await tap_key(KEY_SPACE)
	expect("the new key chooses", page.waiting, "bomb")
	await tap_key(KEY_SPACE)
	await wait_frames(3)
	expect("a key that was taken", [Options.keys.bomb, Options.keys.shoot, held_by(KEY_SPACE), held_by(KEY_X)], [KEY_SPACE, KEY_X, PlayerState.IN_BOMB, PlayerState.IN_SHOT])
	await go_on()
	await tap_key(KEY_X)
	await tap_key(KEY_ESCAPE)
	expect("Esc changes nothing", [page.waiting, Options.keys.bomb, page.page], ["", KEY_SPACE, OptionsPage.Page.KEYS])
	await wait_frames(3)
	await tap_key(KEY_SPACE)   # the bomb now, though it's also ui_accept
	expect("back by the new key", [page.page, page.list.chosen, page.waiting], [OptionsPage.Page.ALL, 4, ""])
	# The gamepad
	await tap("p1_down")
	await tap("p1_shoot")
	expect("the gamepad", [page.page, page.list.count, page.row_text(0), page.row_text(1)], [OptionsPage.Page.PAD, 5, ["Shoot", "A"], ["Focus", "RB"]])
	page.list.choose(1)
	await tap("p1_shoot")
	await tap_key(KEY_T)
	await send_button(JOY_BUTTON_DPAD_UP)
	expect("not a button for that", page.waiting, "focus")
	await send_button(Options.TRIGGER + JOY_AXIS_TRIGGER_RIGHT)
	expect("a trigger", [page.waiting, page.row_text(1)], ["", ["Focus", "RT"]])
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	var seen := []
	for value in [0.2, -0.8, 0.8, 0.0]:
		stick.axis_value = value
		Input.parse_input_event(stick.duplicate())
		Input.flush_buffered_events()
		seen.append(PlayerInput.read("p1_"))
	expect("the stick", seen, [0, PlayerState.IN_LEFT, PlayerState.IN_RIGHT, 0])
	await wait_frames(3)
	await tap("p1_bomb")
	await tap("p1_bomb")
	expect("back to the menu", [menu.current, menu.list.chosen, page.visible], [menu.Page.FIRST, 3, false])
	# Written with the rest, and read again
	var kept := [Options.music, Options.sounds, Options.window, Options.effects, Options.keys.duplicate(), Options.pad.duplicate()]
	Options.reset()
	Options.load_file()
	expect("the options are kept", [Options.music, Options.sounds, Options.window, Options.effects, Options.keys, Options.pad], kept)
	expect("the rest of the file", SavedFile.read(SETTINGS).get("level"), 2.0)
	# A player on S: it isn't the shortcut anymore. And back to the usual ones, from the pause menu
	Options.change(Options.keys, "down", KEY_S)
	StagePlayer.chosen_stage = STAGE
	StagePlayer.chosen_start = {}
	var player: StagePlayer = await open(PLAYER)
	await wait_steps(5)
	await tap_key(KEY_ESCAPE)
	await tap_key(KEY_S)
	expect("S goes down", [player.pause_list.chosen, player.note.visible], [1, false])
	await tap_key(KEY_S)
	await tap_key(KEY_S)
	await tap("p1_shoot")
	expect("the options, paused", [player.options.visible, player.pause_list.visible], [true, false])
	await tap("p1_up")
	await tap("p1_shoot")
	expect("the usual ones", [Options.keys, Options.pad, Options.music, Options.window], [usual_keys, Options.USUAL_PAD, 10, 720])
	await wait_frames(3)
	await tap_key(KEY_ESCAPE)
	await wait_steps(3)
	expect("Esc closes the options only", [player.options.visible, player.pause_list.visible, player.paused], [false, true, true])
	await tap_key(KEY_ESCAPE)
	expect("then the pause", player.paused, false)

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
	expect("the other one does", starts, [{ "level": 1, "character": "reimu", "shot_type": 0, "start_section": "", "full_power": false }])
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

# The rows of the list that's open
func rows_of(player: StagePlayer) -> Array:
	return range(player.rows.size()).map(func(k): return player.row_text(k)[0])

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
				[true, true, frame, ["Resume", "Restart", "Save replay", "Options", "Quit to menu"], 0])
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
	await wait_steps(2)
	await tap_key(KEY_ESCAPE)
	expect("a failed one doesn't pause", [player.paused, player.end_screen.visible, player.end_screen.title, player.end_screen.lines()], [false, true, "CAN'T PLAY", []])
	await wait_steps(StagePlayer.END_WAIT + 5)
	expect("a failed one", rows_of(player), ["Retry", "Quit to menu"])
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
	expect("a replay pauses", [player.paused, player.game.frame, rows_of(player)], [true, frame, ["Resume", "Watch again", "Options", "Quit to menu"]])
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

# ---------------------------------------------------------------------------
# What the player did
# ---------------------------------------------------------------------------

const SCRIPT := "user://menu_test.ir5f"
const CARDS := """class One : SpellCard { name = 'One'; hp = 100; time = 5s; void main() { wait(1000f); } }
class Two : SpellCard { name = 'Two'; hp = 100; time = 5s; void main() { wait(1000f); } }
class Solo : Boss { name = 'A'; position = (100px, 100px); bars = [[One, Two]]; }
class Left : Boss { name = 'L'; position = (100px, 100px); bars = [[One]]; }
class Right : Boss { name = 'R'; position = (280px, 100px); bars = [[Two]]; }
class Both : BossTeam { bosses = [Left, Right]; next_attack = NextAttack.%s; }
"""
const SOLO := CARDS % "ONE_DOWN" + "class Level : Stage { void main() { spawn(Solo); wait(2000f); } }"
const TEAM := "class Level : Stage { void main() { spawn(Both); wait(2000f); } }"
const LEAVES := CARDS % "ONE_DOWN" + "class Last : Stage { void main() { wait(30f); spawn(Right); wait(2000f); } }\nclass Level : Stage { void main() { spawn(Left); wait(200f); go_to(Last); } }"
const SHORT := "class Level : Stage { void main() { wait(20f); } }"

func write_script(text: String, forgets := true) -> void:
	if forgets:
		ECLScripts.clear()   # the same path, another script
	var file := FileAccess.open(SCRIPT, FileAccess.WRITE)
	file.store_string(text)
	file.close()

# Plays a stage. todo: what's done when, frame -> [what, card]
func play_record(script: String, frames: int, todo: Dictionary, lives := 2) -> RunRecord:
	write_script(script)
	var game := GameState.new(1)
	if not game.enemies.start_stage(SCRIPT):
		fail("menus: the test stage doesn't compile")
	DirAccess.remove_absolute(SCRIPT)
	var p := game.player
	p.lives = lives
	var record := RunRecord.new()
	for frame in frames:
		var input := 0
		var doing: Array = todo.get(frame, [])
		if not doing.is_empty():
			match doing[0]:
				"shoot":
					var boss := game.enemies.boss_with(doing[1])
					game.enemies.damage(boss, game.enemies.hp[boss] - game.enemies.next_attack_hp(boss))
				"bomb": input = PlayerState.IN_BOMB
				"hit": game.bullets.spawn(Vector2i(p.x_pos, p.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
				"graze": game.bullets.spawn(Vector2i(p.x_pos + 12 * GameBoard.UNIT, p.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
				"score": p.score += 1000
		game.step(input)
		record.follow(game)
	return record

func count_cards() -> void:
	# [what, stage, what's done, how long, the cards, lives lost, bombs]
	for case in [
			["captured", SOLO, { 150: ["shoot", 0], 400: ["shoot", 0] }, 500, [["One", true], ["Two", true]], 0, 0],
			["still going", SOLO, { 150: ["shoot", 0] }, 400, [["One", true]], 0, 0],
			["bombed", SOLO, { 150: ["bomb"], 350: ["shoot", 0] }, 450, [["One", false], ["Two", true]], 0, 1],   # it ends the first one too
			["hit", SOLO, { 150: ["hit"], 350: ["shoot", 0], 600: ["shoot", 0] }, 700, [["One", false], ["Two", true]], 1, 0],
			["out of time", SOLO, {}, 500, [["One", false]], 0, 0],
			["two bosses", CARDS % "ONE_DOWN" + TEAM, { 200: ["shoot", 0] }, 300, [["One", true], ["Two", false]], 0, 0],   # the other one's is cut short
			["two bosses, one after the other", CARDS % "ALL_DOWN" + TEAM, { 200: ["shoot", 0], 260: ["shoot", 1] }, 400, [["One", true], ["Two", true]], 0, 0],
			["another stage", LEAVES, { 420: ["shoot", 0] }, 500, [["One", false], ["Two", true]], 0, 0]]:
		var record := play_record(case[1], case[3], case[2])
		expect("the cards, " + case[0], [record.cards, record.lives_lost, record.bombs, record.is_closed], [case[4], case[5], case[6], false])
	# The last life: the card going on was seen, and nothing counts after that
	var record := play_record(SOLO, 900, { 100: ["graze"], 200: ["hit"], 400: ["shoot", 0], 600: ["score"] }, 0)
	expect("a game over", [record.cards, record.count_captured(), record.lives_lost, record.graze, record.is_closed, record.score >= 1000], [[["One", false]], 0, 1, 1, true, true])
	record = play_record(SHORT, 100, { 60: ["score"], 70: ["hit"], 80: ["bomb"] })
	expect("a stage finished", [record.cards, record.lives_lost, record.bombs, record.is_closed, record.score], [[], 0, 0, true, 1000])

# ---------------------------------------------------------------------------
# The end screen
# ---------------------------------------------------------------------------

func open_stage(script: String) -> StagePlayer:
	write_script(script)
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = SCRIPT
	var player: StagePlayer = await open(PLAYER)
	return player

func end_stage() -> void:
	var player := await open_stage(SHORT)
	Input.action_press("p1_shoot")   # held to the end: it doesn't choose
	await wait_steps(30)
	expect("a stage clear", [player.end_screen.visible, player.end_screen.title, player.end_screen.list.visible, player.screen.shows_game_over], [true, "STAGE CLEAR", false, false])
	expect("its lines", player.end_screen.lines().map(func(l): return l[0]), ["Score", "Cards captured", "Lives lost", "Bombs used", "Graze"])
	Input.action_release("p1_shoot")
	await tap("p1_shoot")   # too early
	await tap_key(KEY_ESCAPE)
	expect("nothing chosen yet, no pause", [runner.current_scene == player, player.paused], [true, false])
	Input.action_press("p1_shoot")
	await wait_steps(StagePlayer.END_WAIT)
	expect("the list, shoot held", [player.end_screen.list.visible, rows_of(player), runner.current_scene == player], [true, ["Retry", "Save replay", "Quit to menu"], true])
	Input.action_release("p1_shoot")
	var frame := player.replay.frames
	await tap("p1_down")
	await tap("p1_bomb")   # not a way out
	Input.action_press("p1_left")
	await wait_steps(3)
	Input.action_release("p1_left")
	expect("the game sees nothing", [seen_since(player, frame), player.game.player.bombs_used, player.end_screen.list.chosen, runner.current_scene == player], [0, 0, 1, true])
	await tap("p1_shoot")
	expect("a script out of ecl/", player.note.text, "Not saved: only the scripts of ecl/ have replays")
	await wait_steps(StagePlayer.KEPT_AFTER)
	expect("the replay has its end", [player.replay.is_closed, player.replay.frames < player.game.frame], [true, true])
	await tap("p1_up")
	await tap("p1_shoot")
	await wait_steps(3)
	var again := runner.current_scene as StagePlayer
	expect("retry", again != null and again != player and not again.end_screen.visible, true)
	# Game over, on a stage that goes on
	player = await open_stage(SOLO)
	player.game.player.lives = 0
	await wait_steps(3)
	player.game.bullets.spawn(Vector2i(player.game.player.x_pos, player.game.player.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
	await wait_steps(30)
	expect("a game over's screen", [player.end_screen.visible, player.end_screen.title, player.end_screen.lines()[2]], [true, "GAME OVER", ["Lives lost", "1"]])
	await wait_steps(StagePlayer.END_WAIT)
	await tap("p1_up")
	await tap("p1_shoot")
	await wait_steps(3)
	expect("quit", runner.current_scene is StagePlayer, false)
	DirAccess.remove_absolute(SCRIPT)

func end_replay() -> void:
	# Saved before the end: it stops there
	StagePlayer.chosen_replay = saved[0]
	var player: StagePlayer = await open(PLAYER)
	Input.action_press("p1_focus")
	for k in 100:
		if player.end_screen.list.visible:
			break
		await wait_steps(5)
	Input.action_release("p1_focus")
	expect("the end of a replay", [player.end_screen.title, rows_of(player), player.replay.watched, player.record.is_closed], ["REPLAY OVER", ["Watch again", "Quit to menu"], player.replay.frames, true])
	# One where the game ends: its last frames are still played
	player = await open(PLAYER)
	await wait_steps(3)
	player.game.player.state = PlayerState.State.GAME_OVER
	await wait_steps(3)
	var frame := player.game.frame
	await wait_steps(3)
	expect("a game over in a replay", [player.end_screen.title, player.is_over(), player.game.frame > frame], ["GAME OVER", false, true])
	runner.current_scene.free()

# Loses the last life, in a card
func lose(player: StagePlayer) -> void:
	var game := player.game
	game.player.lives = 0
	game.player.invincible = 0
	game.bullets.spawn(Vector2i(game.player.x_pos, game.player.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
	await wait_steps(30 + StagePlayer.END_WAIT)

func use_continues() -> void:
	forget_scores()
	write_script(SOLO)
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = SCRIPT
	StagePlayer.chosen_start = {}
	var player: StagePlayer = await open(PLAYER)
	await wait_steps(130)
	player.game.player.score = 5000
	for n in PlayerState.MAX_CONTINUES:
		await lose(player)
		var frame := player.game.frame
		await wait_steps(5)
		expect("continue %d" % n, [rows_of(player)[0], player.row_text(0)[1], player.game.frame], ["Continue", "%d left" % (PlayerState.MAX_CONTINUES - n), frame])
		await tap("p1_shoot")
		await wait_steps(3)
		var p := player.game.player
		expect("back in the game", [player.end_screen.visible, player.end_screen.list.visible, player.has_ended(), p.continues, p.lives, p.bombs, p.power, p.score < 9000 if n > 0 else p.score == 0],   # the items of the last death give points at full power
				[false, false, false, n + 1, p.character.start_lives, p.character.start_bombs, PlayerState.MAX_POWER, true])
		expect("the card goes on", [player.record.is_closed, player.record.cards.size(), player.game.frame > frame], [false, 0, true])
	var scores := Scores.load_file()
	expect("the best is from before", scores.best_score(SCRIPT, 1, "reimu", 0), 5000)
	player.game.player.score = 9000   # doesn't count anymore
	await lose(player)
	expect("no more", [rows_of(player)[0], player.end_screen.about, player.end_screen.lines()[-1]], ["Retry", "", ["Continues", str(PlayerState.MAX_CONTINUES)]])
	runner.current_scene.free()
	scores = Scores.load_file()
	expect("the best and the card", [scores.best_score(SCRIPT, 1, "reimu", 0), scores.stage_cards(SCRIPT)], [5000, [0, 1]])
	expect("the card once", scores.data.stages[ScriptFolder.built_in(SCRIPT)].values(), [[0.0, 1.0]])
	forget_scores()
	Scores.path = "user://tests_scores.json"
	replay_continue()

# The buttons of a game with a continue give the same game again, slow motion or not
func replay_continue() -> void:
	for slow in [false, true]:
		var ends := []
		for run in 2:
			var game := GameState.new(7)
			if slow:
				var owner := game.enemies.spawn(Vector2i(20 * GameBoard.UNIT, 20 * GameBoard.UNIT), 100, 0, 0, 0, true)
				game.speed.change(128, 0, false, owner, game.enemies.generation[owner], 0)
			game.player.lives = 0
			for f in 300:
				if f == 10:
					game.bullets.spawn(Vector2i(game.player.x_pos, game.player.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
				if f == 5 and game.player.can_continue():
					fail("menus: a continue without a game over")
				game.step(PlayerState.IN_CONTINUE if f in [5, 100, 150] else 0)
			ends.append(game.state_hash())
			expect("one continue", [game.player.continues, game.player.is_playing(), game.speed.is_normal()], [1, true, not slow])
		expect("the same game", ends[0], ends[1])
	var replay := Replay.new()
	replay.read_buttons("%dx3" % PlayerState.IN_CONTINUE, 3)
	expect("a replay takes it", replay.error, "")

# ---------------------------------------------------------------------------
# Practice
# ---------------------------------------------------------------------------

const SECTIONS := """class Never : Stage { void main() { section("never"); } }
class Level : Stage { void main() { section("one"); wait(50f); This.part(); section("one"); section("a name that is much too long"); wait(1000f); }
	void part() { section("two"); wait(30f); } }"""

func open_page(path: String) -> SetupPage:
	SavedFile.write(SETTINGS, {})
	var page := SetupPage.new()
	runner.root.add_child(page)
	page.open(path)
	return page

func names_of(page: SetupPage) -> Array:
	return range(page.rows.size()).map(func(k): return page.row_text(k)[0])

const EXTRA := """class Level : Stage { has_difficulty = false; full_power = true;
	void main() { section("one"); wait(1000f); } }"""

# A stage without difficulties, that starts at full power
func play_extra() -> void:
	write_script(EXTRA)
	SavedFile.write(SETTINGS, {})
	var page := open_page(SCRIPT)
	expect("no difficulty", [page.has_difficulty, names_of(page)], [false, ["Character", "Shot type", "Start from", "Start"]])
	page.level = 3   # chosen for another stage: remembered, not played
	var starts := []
	page.started.connect(func(start): starts.append(start))
	page.start()
	expect("the usual one is played", [starts[0].level, starts[0].full_power, int(SavedFile.read(SETTINGS).level)], [SetupPage.USUAL_LEVEL, false, 3])
	page.open(STAGE)
	expect("another stage has them", [page.has_difficulty, page.level, names_of(page)[0]], [true, 3, "Difficulty"])
	page.free()
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = SCRIPT
	StagePlayer.chosen_start = starts[0]
	var player: StagePlayer = await open(PLAYER)
	expect("full power, and it counts", [player.failed, player.game.player.power, player.is_counted()], [false, PlayerState.MAX_POWER, true])
	var again := Replay.new()
	again.script_path = player.replay.script_path
	again.character = player.replay.character
	again.power = player.replay.power
	var game := again.make_game()
	expect("its replay too", [again.start_script(game), game.player.power], [true, PlayerState.MAX_POWER])
	write_script("class Level : Stage { full_power = Player.lives > 1; void main() { wait(9f); } }")
	var compiler := StgCompiler.new()
	compiler.quiet = true
	compiler.compile("options", FileAccess.get_file_as_string(SCRIPT))
	expect("not known before it starts", "\n".join(compiler.errors).contains("true or false"), true)

func practise() -> void:
	write_script(SHORT)
	var page := open_page(SCRIPT)
	expect("a stage without sections", [names_of(page), page.sections.size()], [["Difficulty", "Character", "Shot type", "Start"], 1])
	# Written again: the page reads it again
	write_script(SECTIONS, false)
	page.open(SCRIPT)
	expect("its sections", Array(page.sections), ["", "never", "one", "a name that is much too long", "two"])
	var starts := []
	page.started.connect(func(start): starts.append(start))
	page.start()
	page.list.choose(page.rows.find(SetupPage.Row.SECTION))
	for k in 3:
		page.change(1)
	expect("from a section", [names_of(page), page.list.chosen, page.row_text(3)[1], page.row_text(4)[1]],
			[["Difficulty", "Character", "Shot type", "Start from", "Power", "Start"], 3, "< a name that is ... >", "< full >"])
	page.start()
	page.list.choose(page.rows.find(SetupPage.Row.POWER))
	page.change(1)
	page.start()
	page.list.choose(page.rows.find(SetupPage.Row.SECTION))
	for k in 3:
		page.change(-1)
	expect("back to the beginning", [names_of(page), page.list.chosen], [["Difficulty", "Character", "Shot type", "Start from", "Start"], 3])
	page.change(-1)
	expect("around", page.sections[page.section], "two")
	expect("what it starts", starts.map(func(s): return [s.start_section, s.full_power]), [["", false], ["a name that is much too long", true], ["a name that is much too long", false]])
	page.open(SCRIPT)
	expect("not remembered", [page.section, page.full_power, SavedFile.read(SETTINGS).has("start_section")], [0, true, false])
	page.free()
	# Played: Retry starts there again
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = SCRIPT
	StagePlayer.chosen_start = { "level": 1, "character": "reimu", "shot_type": 0, "start_section": "two", "full_power": true }
	var player: StagePlayer = await open(PLAYER)
	for title in ["practice", "practice again"]:
		expect(title, [player.failed, player.is_practice(), player.replay.section, player.game.player.power, player.game.enemies.stage_finished()], [false, true, "two", PlayerState.MAX_POWER, false])
		player.game.player.state = PlayerState.State.GAME_OVER
		await wait_steps(2)
		expect(title + ", the end", [player.end_screen.title, player.end_screen.about], ["GAME OVER", "PRACTICE: two"])
		await tap_key(KEY_R)
		await wait_steps(3)
		player = runner.current_scene
	# From the beginning: it isn't practice
	StagePlayer.chosen_start = { "level": 1, "character": "reimu", "shot_type": 0, "start_section": "", "full_power": false }
	player = await open(PLAYER)
	player.game.player.state = PlayerState.State.GAME_OVER
	await wait_steps(2)
	expect("the whole stage", [player.is_practice(), player.end_screen.about, player.game.player.power < PlayerState.MAX_POWER], [false, "", true])
	check_errors("a section")
	# One that's never reached: it says so
	StagePlayer.chosen_start = { "start_section": "never", "full_power": true }
	player = await open(PLAYER)
	await wait_steps(3)
	expect("never reached", [player.failed, player.end_screen.title, listener.ours.size() > 0 and "never reaches the section" in listener.ours[0]], [true, "CAN'T PLAY", true])
	listener.forget()
	StagePlayer.chosen_start = {}
	# A stage with mistakes still has its page
	write_script("class Level : Stage { void main() { wait(; } }")
	page = open_page(SCRIPT)
	expect("a stage with mistakes", names_of(page), ["Difficulty", "Character", "Shot type", "Start"])
	page.free()
	listener.forget()
	runner.current_scene.free()
	DirAccess.remove_absolute(SCRIPT)

# Every section of the stages is reached, with both powers
func reach_sections() -> void:
	var count := 0
	var menu: GDScript = load("res://scenes/menu.gd")
	for path in menu.list_stages():
		for section in SetupPage.list_sections(path).slice(1):
			for power in [-1, PlayerState.MAX_POWER]:
				var replay := Replay.new()
				replay.script_path = path
				replay.section = section
				replay.power = power
				var game := replay.make_game()
				if not replay.start_script(game):
					fail("menus: %s doesn't start from \"%s\"" % [path, section])
				for k in 120:
					game.step(0)
				if game.enemies.stage_finished() or (power != -1 and game.player.power != power):
					fail("menus: %s from \"%s\": it's over, or the power is %d" % [path, section, game.player.power])
				count += 1
	check_errors("the sections")
	if count == 0:
		fail("menus: no stage has sections")

# ---------------------------------------------------------------------------
# Scores
# ---------------------------------------------------------------------------

const SCORES := "user://menu_tests_scores.json"   # not the player's
const EMPTY := { "format": 1, "best": {}, "stages": {}, "spells": {} }
const KEY := STAGE + " | 1 | reimu | 0"

func aside(number: int) -> String:
	return "user://menu_tests_scores.damaged%d.json" % number

func write_scores(text: String) -> void:
	var file := FileAccess.open(SCORES, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func forget_scores() -> void:
	Scores.path = SCORES
	for path in [SCORES, aside(1), aside(2)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func record_of(score: int, cards: Array) -> RunRecord:
	var record := RunRecord.new()
	record.score = score
	record.cards = cards
	record.is_closed = true
	return record

func read_scores() -> void:
	forget_scores()
	var scores := Scores.load_file()
	expect("no scores", [scores.data, scores.is_damaged, scores.is_newer], [EMPTY, false, false])
	# Damaged: empty, and the next one written sets it aside, whole
	var number := 0
	for text in ["{", "[]", "3", "{\"format\": 1}", "{\"format\": \"1\", \"best\": {}, \"stages\": {}, \"spells\": {}}",
			"{\"format\": 1, \"best\": [], \"stages\": {}, \"spells\": {}}", "{\"best\": {}, \"stages\": {}, \"spells\": {}}", "x".repeat(SavedFile.MAX_BYTES + 1)]:
		if number == 2:
			forget_scores()
			number = 0
		number += 1
		write_scores(text)
		var what: String = text.left(40)
		expect("damaged: " + what, [Scores.load_file().is_damaged, Scores.load_file().data], [true, EMPTY])
		Scores.add_spell("res://ecl/cards/a.ir5f", record_of(0, [["A", true]]))
		expect("set aside: " + what, [FileAccess.get_file_as_string(aside(number)) == text, Scores.load_file().spell_count("res://ecl/cards/a.ir5f")], [true, [1, 1]])
	# From a newer version: nothing is touched
	forget_scores()
	var newer := "{\"format\": 2, \"best\": {}, \"more\": 5}"
	write_scores(newer)
	Scores.add_spell("res://ecl/cards/a.ir5f", record_of(0, [["A", true]]))
	expect("a newer version", [Scores.load_file().is_newer, Scores.load_file().data, FileAccess.get_file_as_string(SCORES), FileAccess.file_exists(aside(1))], [true, EMPTY, newer, false])
	# Wrong values inside: those are forgotten, not the others
	for case in [["5", 0], ["{}", 0], ["{\"score\": \"9\"}", 0], ["{\"score\": -5}", 0], ["{\"score\": 1.5}", 0], ["{\"score\": 1e300}", 0], ["{\"score\": 7}", 7]]:
		write_scores("{\"format\": 1, \"best\": {\"%s\": %s}, \"stages\": {}, \"spells\": {}}" % [KEY, case[0]])
		expect("a best score: " + case[0], [Scores.load_file().best_score(STAGE, 1, "reimu", 0), Scores.load_file().best_score(STAGE, 2, "reimu", 0)], [case[1], 0])
	for case in [["5", [0, 0]], ["[1]", [0, 0]], ["[3, 12]", [3, 12]], ["[5, 2]", [0, 2]], ["[\"1\", 2]", [0, 2]], ["[-1, -1]", [0, 0]], ["[null, null]", [0, 0]]]:
		write_scores("{\"format\": 1, \"best\": {}, \"stages\": {\"%s\": {\"A\": %s}, \"b\": 5}, \"spells\": {\"c\": %s}}" % [STAGE, case[0], case[0]])
		scores = Scores.load_file()
		expect("a count: " + case[0], [scores.spell_count("c"), scores.stage_cards(STAGE), scores.stage_cards("b")], [case[1], [int(case[1][0] > 0), int(case[1][1] > 0)], [0, 0]])

func add_scores() -> void:
	forget_scores()
	var played := Replay.new()
	played.script_path = STAGE
	played.level = 1
	# [score, is it whole, cards] -> [best, its version, cards of the stage]
	var step := 0
	for case in [
			[[100, true, []], [100, "0", [0, 0]]],
			[[90, true, [["One", false], ["Two", true]]], [100, "0", [1, 2]]],
			[[500, false, [["One", true]]], [100, "0", [2, 2]]],   # quit: only its cards
			[[100, true, []], [100, "0", [2, 2]]],
			[[2000000000000, true, [["\u00e9 \"q\"", false]]], [2000000000000, "4", [2, 3]]]]:
		Scores.add_stage(played, record_of(case[0][0], case[0][2]), str(step), case[0][1])
		var scores := Scores.load_file()
		expect("game %d" % step, [scores.best_score(STAGE, 1, "reimu", 0), scores.data.best[KEY].version, scores.stage_cards(STAGE)], case[1])
		step += 1
	var after := Scores.load_file()
	expect("the counts", after.data.stages[STAGE], { "One": [1.0, 2.0], "Two": [1.0, 1.0], "\u00e9 \"q\"": [0.0, 1.0] })
	expect("older", [after.is_older(STAGE, 1, "reimu", 0, "4"), after.is_older(STAGE, 1, "reimu", 0, "5"), after.is_older(STAGE, 0, "reimu", 0, "5")], [false, true, false])
	expect("the others", [after.best_score(STAGE, 0, "reimu", 0), after.best_score(STAGE, 1, "x", 0), after.best_score(STAGE, 1, "reimu", 1)], [0, 0, 0])

# Plays a stage in its scene: score, then how it's left
func play_scored(script: String, start: Dictionary, score: int, ends: bool, steps := 5) -> StagePlayer:
	write_script(script)
	StagePlayer.chosen_replay = ""
	StagePlayer.chosen_stage = SCRIPT
	StagePlayer.chosen_start = { "level": 2, "character": "reimu", "shot_type": 1, "start_section": "", "full_power": false }.merged(start, true)
	var player: StagePlayer = await open(PLAYER)
	player.game.player.score = score
	await wait_steps(steps)
	if ends:
		player.game.player.state = PlayerState.State.GAME_OVER
		await wait_steps(3)
	return player

func best_now() -> int:
	return Scores.load_file().best_score(SCRIPT, 2, "reimu", 1)

func keep_stage_scores() -> void:
	forget_scores()
	var player := await play_scored(SECTIONS, {}, 1000, true)
	expect("a first score", [player.end_screen.about, best_now()], ["NEW BEST", 0])
	runner.current_scene.free()   # any way out
	expect("it's kept", best_now(), 1000)
	player = await play_scored(SECTIONS, {}, 900, true)
	expect("a lower one", [player.end_screen.about, player.screen.hi_score, player.best_before], ["", 1000, 1000])
	player.game.player.score = 1200   # an item still falling
	await wait_steps(3)
	expect("it goes up", player.end_screen.about, "NEW BEST")
	await wait_steps(StagePlayer.KEPT_AFTER)
	expect("kept without leaving", best_now(), 1200)
	player.game.player.score = 9999
	runner.current_scene.free()
	expect("only once", best_now(), 1200)
	# The page shows it
	var page := open_page(SCRIPT)
	page.level = 2
	page.shot_type = 1
	expect("on the page", page.score_lines(), ["Best  1,200", ""])
	page.level = 1
	expect("another difficulty", page.score_lines()[0], "Best  none yet")
	page.level = 2
	write_script(SECTIONS + "\n// edited")
	page.open(SCRIPT)
	page.level = 2
	page.shot_type = 1
	expect("once edited", page.score_lines()[0], "Best  1,200  (older version)")
	page.section = 1
	expect("for practice", page.score_lines(), ["Practice: the score isn't kept", ""])
	page.free()
	# What doesn't count
	for case in [["left before the end", {}, false], ["practice", { "start_section": "two" }, true], ["full power", { "full_power": true }, true]]:
		player = await play_scored(SECTIONS, case[1], 5000, case[2])
		expect(case[0], player.end_screen.about == "NEW BEST", false)
		runner.current_scene.free()
		expect(case[0] + ", the best", best_now(), 1200)
	player = await play_scored(SECTIONS, {}, 5000, false)
	player.failed = true
	await wait_steps(3)
	runner.current_scene.free()
	expect("a failed one", best_now(), 1200)
	StagePlayer.chosen_replay = saved[0]
	var before := FileAccess.get_file_as_string(SCORES)
	player = await open(PLAYER)
	player.game.player.score = 5000
	player.game.player.state = PlayerState.State.GAME_OVER
	await wait_steps(3)
	expect("a replay", player.end_screen.about, "")
	runner.current_scene.free()
	expect("a replay changes nothing", FileAccess.get_file_as_string(SCORES), before)
	# The cards of a stage that's left: the one going on counts if it's lost
	for case in [[false, [0, 0]], [true, [0, 1]]]:
		player = await play_scored(SOLO, {}, 0, false, 130)
		if player.game.player.spell_seen[0] == 0:
			fail("menus: the card didn't start")
		if case[0]:
			player.game.player.spell_failed.fill(1)
		runner.current_scene.free()
		expect("left in a card, lost: %s" % case[0], Scores.load_file().stage_cards(SCRIPT), case[1])
	page = open_page(SCRIPT)
	expect("the cards on the page", page.score_lines()[1], "Cards captured  0 of the 1 seen")
	page.free()
	# A stage of a pack or not: the page and the game see the same files
	for path in load("res://scenes/menu.gd").list_stages():
		page = open_page(path)
		StagePlayer.chosen_replay = ""
		StagePlayer.chosen_stage = path
		StagePlayer.chosen_start = {}
		player = await open(PLAYER)
		expect("the version of " + path, [page.version == player.version, page.version != ""], [true, true])
		var used := Replay.list_used()   # what a replay says it was made with
		expect("the files of " + path, [used.has(Character.path_of("reimu")), used.has(path)], [true, true])
		page.free()
	runner.current_scene.free()
	StagePlayer.chosen_stage = ""

func keep_spell_scores() -> void:
	forget_scores()
	write_script(CARDS % "ONE_DOWN")
	var test: SpellTest = await open("res://scenes/spell_test.tscn")
	# Its own card: the ones of the folder may change
	write_script("class One : SpellCard { name = 'One'; hp = 100; time = 5s; void main() { wait(1000f); } }")
	test.cards = PackedStringArray([SCRIPT])
	test.card = 0
	test.start()
	expect("the test card", test.card_ok, true)
	var counts := []
	for case in ["left", "captured", "lost", "invincible"]:
		if case == "invincible":
			test.invincible = true
			test.start()
		await wait_steps(100)
		if not test.game.enemies.spell_active[0]:
			fail("menus: the test card isn't going on")
		match case:
			"captured", "invincible":
				test.game.enemies.damage(test.game.enemies.boss_with(0), 1000)
				await wait_steps(5)
			"lost": test.game.player.spell_failed.fill(1)
		test.start()
		counts.append(Scores.load_file().spell_count(SCRIPT))
	expect("the tries", counts, [[0, 0], [1, 1], [1, 2], [1, 2]])
	# In the menu's list
	var menu := await open(MENU)
	menu.open_page(menu.Page.SPELLS)
	menu.scripts = PackedStringArray([SCRIPT, "res://ecl/cards/%s.ir5f" % "a".repeat(40)])
	expect("in the list", [menu.row_text(0), menu.row_text(1)], [["menu_test", "1 / 2"], ["a".repeat(27) + "...", "-"]])
	runner.current_scene.free()
	SpellTest.chosen_card = ""
	forget_scores()
