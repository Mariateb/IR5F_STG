extends Node2D
class_name OptionsPage

# Changes the Options: a page of the menu, and of the pause menu. Up / down to
# choose a row, left / right to change it; "Keys" and "Gamepad" open a list of
# the actions, where shoot waits for a new key. Whoever shows it calls
# read_keys() each frame. The options are written when it closes.

signal left   # it closed

enum Page { ALL, KEYS, PAD }
enum Row { MUSIC, SOUNDS, WINDOW, EFFECTS, KEYS, PAD, RESET }

const ROWS := [Row.MUSIC, Row.SOUNDS, Row.WINDOW, Row.EFFECTS, Row.KEYS, Row.PAD, Row.RESET]
const TITLES := { Page.ALL: "Options", Page.KEYS: "Keys", Page.PAD: "Gamepad" }
const HINT := "Left/Right: change    {bomb}: back"
const KEYS_HINT := "{shoot}: change    {bomb}: back"
const WAITING := "Press the new one    Esc: cancel"
const RESET := "Back to the usual ones"

# Places, px from the field's top (baselines)
const TITLE_Y := 90.0
const FIRST_ROW_Y := 160.0
const SIDE := 60.0
const HINT_Y := 420.0
const SHADE := Color(0, 0, 0, 0.55)

var page := Page.ALL
var waiting := ""         # the action that waits for its new key, "" = none
var is_settling := false  # the key just chosen is still held: it's not for the page
var list := MenuList.new()

func _ready() -> void:
	list.top = FIRST_ROW_Y
	list.side = SIDE
	add_child(list)

# Opens it, on its first row
func open() -> void:
	visible = true
	waiting = ""
	is_settling = false
	show_page(Page.ALL, 0)

func close() -> void:
	visible = false
	Options.write()
	left.emit()

func show_page(to: Page, at: int) -> void:
	page = to
	list.show_rows(ROWS.size() if to == Page.ALL else actions().size(), row_text, at)
	queue_redraw()

# The actions of the page: the directions of a gamepad don't change
func actions() -> Array:
	return Options.ACTIONS.slice(Options.FIRST_BUTTON) if page == Page.PAD else Options.ACTIONS

# Does what was just pressed
func read_keys() -> void:
	if waiting != "":
		return
	if is_settling:
		is_settling = is_anything_held()
		return
	match list.read_keys():
		MenuList.Pressed.PICK: pick()
		MenuList.Pressed.LEFT: change(-1)
		MenuList.Pressed.RIGHT: change(1)
		MenuList.Pressed.BACK:
			if page == Page.ALL:
				close()
			else:
				show_page(Page.ALL, ROWS.find(Row.KEYS if page == Page.KEYS else Row.PAD))

func is_anything_held() -> bool:
	for pair: Array in Options.ACTIONS:
		if Input.is_action_pressed(Options.PREFIX + pair[0]):
			return true
	return Input.is_action_pressed("ui_accept") or Input.is_action_pressed("ui_cancel")

# Opens a list, or waits for a key
func pick() -> void:
	if page != Page.ALL:
		waiting = actions()[list.chosen][0]
	else:
		match ROWS[list.chosen]:
			Row.KEYS: show_page(Page.KEYS, 0)
			Row.PAD: show_page(Page.PAD, 0)
			Row.RESET:
				Options.reset()
				is_settling = true   # the keys aren't the same
	redraw()

# Changes the chosen row
func change(by: int) -> void:
	if page != Page.ALL:
		return
	match ROWS[list.chosen]:
		Row.MUSIC:
			Options.music = clampi(Options.music + by, 0, Options.MAX_VOLUME)
			Options.apply_volumes()
		Row.SOUNDS:
			Options.sounds = clampi(Options.sounds + by, 0, Options.MAX_VOLUME)
			Options.apply_volumes()
		Row.WINDOW:
			var windows := Options.list_windows()
			Options.window = windows[posmod(windows.find(Options.window) + by, windows.size())]
			Options.apply_window()
		Row.EFFECTS:
			Options.effects = posmod(Options.effects + by, RenderSettings.Effects.size()) as RenderSettings.Effects
			RenderSettings.shared.set_effects(Options.effects)
	redraw()

# The new key or button, while it waits for one
func _input(event: InputEvent) -> void:
	if waiting == "" or not visible:
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if not event.pressed or event.echo:
			return
		if event.keycode == KEY_ESCAPE:
			stop_waiting()
		elif page == Page.KEYS and Options.is_key_allowed(event.physical_keycode):
			Options.change(Options.keys, waiting, event.physical_keycode)
			stop_waiting()
	elif page == Page.PAD:
		var button := Options.pressed_button(event)
		if button != -1:
			get_viewport().set_input_as_handled()
			Options.change(Options.pad, waiting, button)
			stop_waiting()

func stop_waiting() -> void:
	waiting = ""
	is_settling = true
	redraw()

func redraw() -> void:
	list.queue_redraw()
	queue_redraw()

# A row, as the list shows it
func row_text(k: int) -> Array:
	if page != Page.ALL:
		var action: Array = actions()[k]
		if action[0] == waiting:
			return [action[1], "..."]
		return [action[1], Options.key_name(action[0]) if page == Page.KEYS else Options.PAD_NAMES[Options.pad[action[0]]]]
	match ROWS[k]:
		Row.MUSIC: return ["Music", "< %d %% >" % (Options.music * 100 / float(Options.MAX_VOLUME))]
		Row.SOUNDS: return ["Sounds", "< %d %% >" % (Options.sounds * 100 / float(Options.MAX_VOLUME))]
		Row.WINDOW: return ["Window", "< Fullscreen >" if Options.window == Options.FULLSCREEN else "< %d x %d >" % [Options.window_size(Options.window).x, Options.window]]
		Row.EFFECTS: return ["Effects", "< %s >" % ["All", "Few", "None"][Options.effects]]
		Row.KEYS: return ["Keys", "..."]
		Row.PAD: return ["Gamepad", "..."]
	return [RESET, " "]

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(ScreenLayout.FIELD_SIZE)), SHADE)
	MenuList.draw_centered(self, TITLES[page], TITLE_Y, UiFont.HUGE, MenuList.TEXT)
	MenuList.draw_centered(self, WAITING if waiting != "" else Options.with_keys(HINT if page == Page.ALL else KEYS_HINT), HINT_Y, UiFont.SMALL, MenuList.CHOSEN if waiting != "" else MenuList.DIM)
