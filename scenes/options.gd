extends RefCounted
class_name Options

# The player's settings: volumes, keys, gamepad buttons, window, effects. Kept in the same
# file as the choices of the setup page (SetupPage.settings_path). Every scene
# that plays something calls Options.start() first; OptionsPage changes them.
# Whatever makes no sense in the file is as usual.

const MAX_VOLUME := 10
const MUSIC := &"Music"      # audio buses
const SOUNDS := &"Sounds"
const PREFIX := "p1_"
# The actions the player can change: [action, name]
const ACTIONS := [["up", "Up"], ["down", "Down"], ["left", "Left"], ["right", "Right"], ["shoot", "Shoot"],
		["focus", "Focus"], ["bomb", "Bomb"], ["charge", "Charge"], ["pause", "Pause"]]
const FIRST_BUTTON := 4      # the ones after the directions can have a gamepad button

# Gamepad buttons. A trigger is TRIGGER + its axis
const TRIGGER := 100
const USUAL_PAD := { "shoot": JOY_BUTTON_A, "focus": JOY_BUTTON_RIGHT_SHOULDER, "bomb": JOY_BUTTON_B, "charge": JOY_BUTTON_X, "pause": JOY_BUTTON_START }
const PAD_NAMES := { JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
		JOY_BUTTON_LEFT_STICK: "Left stick", JOY_BUTTON_RIGHT_STICK: "Right stick", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
		TRIGGER + JOY_AXIS_TRIGGER_LEFT: "LT", TRIGGER + JOY_AXIS_TRIGGER_RIGHT: "RT" }
const PAD_DIRECTIONS := { "up": [JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0],
		"left": [JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0], "right": [JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0] }
const DEADZONE := 0.4        # of the stick: how far it's pushed before it counts

# Window sizes, in px across the game's height. FULLSCREEN is the whole screen
const WINDOWS := [480, 720, 960, 1200, 1440, 1920]
const FULLSCREEN := 0
const USUAL_WINDOW := 720

static var music := MAX_VOLUME
static var sounds := MAX_VOLUME
static var window := USUAL_WINDOW
static var effects := RenderSettings.Effects.ALL   # how many
static var keys := {}         # action -> physical key
static var pad := {}          # action -> button
static var usual_keys := {}   # the ones of Project Settings > Input Map
static var is_started := false

# Reads the settings and applies them, the first time only
static func start() -> void:
	if is_started:
		return
	is_started = true
	load_file()

# Reads the settings and applies them
static func load_file() -> void:
	find_usual_keys()
	var saved := SavedFile.read(SetupPage.settings_path)
	music = SavedFile.read_int(saved, "music", 0, MAX_VOLUME, MAX_VOLUME)
	sounds = SavedFile.read_int(saved, "sounds", 0, MAX_VOLUME, MAX_VOLUME)
	window = SavedFile.read_int(saved, "window", 0, WINDOWS.back(), USUAL_WINDOW)
	if window != FULLSCREEN and not window in WINDOWS:
		window = USUAL_WINDOW
	effects = SavedFile.read_int(saved, "effects", 0, RenderSettings.Effects.size() - 1, RenderSettings.Effects.ALL) as RenderSettings.Effects
	RenderSettings.shared.set_effects(effects)
	keys = read_buttons(saved.get("keys"), usual_keys, is_key_allowed)
	pad = read_buttons(saved.get("pad"), USUAL_PAD, func(b): return PAD_NAMES.has(b))
	apply_volumes()
	apply_buttons()
	if window != USUAL_WINDOW:
		apply_window()

# Writes them, with what else is in the file
static func write() -> void:
	var saved := SavedFile.read(SetupPage.settings_path)
	saved.merge({ "music": music, "sounds": sounds, "window": window, "effects": effects, "keys": keys, "pad": pad }, true)
	if not SavedFile.write(SetupPage.settings_path, saved):
		push_warning("The options can't be written in %s" % SetupPage.settings_path)

# Back to the usual ones
static func reset() -> void:
	music = MAX_VOLUME
	sounds = MAX_VOLUME
	effects = RenderSettings.Effects.ALL
	RenderSettings.shared.set_effects(effects)
	keys = usual_keys.duplicate()
	pad = USUAL_PAD.duplicate()
	apply_volumes()
	apply_buttons()
	if window != USUAL_WINDOW:
		window = USUAL_WINDOW
		apply_window()

# ---------------------------------------------------------------------------
# Keys and buttons
# ---------------------------------------------------------------------------

# The keys of the project, before any is changed
static func find_usual_keys() -> void:
	if not usual_keys.is_empty():
		return
	for action: Array in ACTIONS:
		for event in InputMap.action_get_events(PREFIX + action[0]):
			if event is InputEventKey:
				usual_keys[action[0]] = int(event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
				break

# The buttons of the file. All of them are as usual if one is missing, wrong or there twice
static func read_buttons(saved: Variant, usual: Dictionary, is_allowed: Callable) -> Dictionary:
	if not saved is Dictionary:
		return usual.duplicate()
	var found := {}
	for action: String in usual:
		var button := SavedFile.read_int(saved, action, 0, 1 << 30, -1)
		if button == -1 or not is_allowed.call(button) or button in found.values():
			return usual.duplicate()
		found[action] = button
	return found

# Test for a key the player can choose: not the ones the menus and the tools use
static func is_key_allowed(key: int) -> bool:
	return key > 0 and not key in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_META] and not (key >= KEY_F1 and key <= KEY_F12) and OS.get_keycode_string(key) != ""

# Gives an action another button. The action that had it takes the old one
static func change(buttons: Dictionary, action: String, button: int) -> void:
	var other: Variant = buttons.find_key(button)
	if other != null:
		buttons[other] = buttons[action]
	buttons[action] = button
	apply_buttons()

# Puts the keys and the buttons in the InputMap
static func apply_buttons() -> void:
	for pair: Array in ACTIONS:
		var action: String = pair[0]
		InputMap.action_erase_events(PREFIX + action)
		InputMap.action_set_deadzone(PREFIX + action, DEADZONE)
		if keys.has(action):
			var key := InputEventKey.new()
			key.physical_keycode = keys[action]
			InputMap.action_add_event(PREFIX + action, key)
		if PAD_DIRECTIONS.has(action):
			add_button(action, PAD_DIRECTIONS[action][0])
			add_axis(action, PAD_DIRECTIONS[action][1], PAD_DIRECTIONS[action][2])
		elif pad[action] >= TRIGGER:
			add_axis(action, pad[action] - TRIGGER, 1.0)
		else:
			add_button(action, pad[action])

static func add_button(action: String, button: int) -> void:
	var event := InputEventJoypadButton.new()
	event.device = -1   # any gamepad
	event.button_index = button as JoyButton
	InputMap.action_add_event(PREFIX + action, event)

static func add_axis(action: String, axis: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = -1
	event.axis = axis as JoyAxis
	event.axis_value = value
	InputMap.action_add_event(PREFIX + action, event)

# The button an event presses, -1 if it isn't one the player can choose
static func pressed_button(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.pressed and PAD_NAMES.has(int(event.button_index)):
		return event.button_index
	if event is InputEventJoypadMotion and event.axis_value > DEADZONE and PAD_NAMES.has(TRIGGER + event.axis):
		return TRIGGER + event.axis
	return -1

# Test for a key that's one of the player's: it isn't a shortcut then (R, S, Q)
static func is_game_key(event: InputEventKey) -> bool:
	return int(event.physical_keycode) in keys.values()

# What's written on a key, on this keyboard
static func key_name(action: String) -> String:
	var key: int = keys.get(action, KEY_NONE)
	if DisplayServer.get_name() != "headless":
		key = DisplayServer.keyboard_get_keycode_from_physical(key as Key)
	return OS.get_keycode_string(key)

# A hint with the player's keys: "{shoot}: start" -> "Z: start"
static func with_keys(text: String) -> String:
	for pair: Array in ACTIONS:
		text = text.replace("{%s}" % pair[0], key_name(pair[0]))
	return text

# ---------------------------------------------------------------------------
# Volume and window
# ---------------------------------------------------------------------------

# Sets the volume of the two buses
static func apply_volumes() -> void:
	for pair in [[MUSIC, music], [SOUNDS, sounds]]:
		var bus := find_bus(pair[0])
		var share: float = pair[1] / float(MAX_VOLUME)
		AudioServer.set_bus_mute(bus, share == 0.0)
		AudioServer.set_bus_volume_linear(bus, share * share)   # squared: the steps sound even

# An audio bus, made if it isn't there
static func find_bus(name: StringName) -> int:
	var bus := AudioServer.get_bus_index(name)
	if bus == -1:
		bus = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, name)
	return bus

# The windows that fit on this screen, then the whole screen
static func list_windows() -> Array:
	var room := DisplayServer.screen_get_usable_rect().size
	var found := WINDOWS.filter(func(height): return height == WINDOWS[0] or (height <= room.y and window_size(height).x <= room.x))
	return found + [FULLSCREEN]

@warning_ignore("integer_division")
static func window_size(height: int) -> Vector2i:
	return Vector2i(height * ScreenLayout.SCREEN_SIZE.x / ScreenLayout.SCREEN_SIZE.y, height)

# Resizes the window, in the middle of its screen
@warning_ignore("integer_division")
static func apply_window() -> void:
	if window == FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var size := window_size(window)
	DisplayServer.window_set_size(size)
	var room := DisplayServer.screen_get_usable_rect()
	DisplayServer.window_set_position(room.position + (room.size - size) / 2)
