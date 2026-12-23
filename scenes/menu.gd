extends Node2D

# The first scene: choose what to run. Up / down to choose, shoot (Z) or Enter
# to start. "Stages" and "Spells" each open a list: every stage or card of
# ecl/, then the packs'. "Replays": the ones saved with S, the last one first.
# Bomb (X) or Esc goes back. Drawn over the screen art
# (ScreenLayout.FRAME), like the other scenes, the menu itself where the field goes.

const STAGES_DIR := "res://ecl/stages"
const STAGE_PLAYER := "res://scenes/stage_player.tscn"
const SPELL_TEST := "res://scenes/spell_test.tscn"

enum Page { FIRST, STAGES, SPELLS, REPLAYS }

# The first page: [the list it opens, a line about it]
const CHOICES := [
	[Page.STAGES, "Plays a stage of ecl/stages or of a pack"],
	[Page.SPELLS, "Tests a card of ecl/cards or of a pack, F1 for the keys"],
	[Page.REPLAYS, "Watches a game you saved with S"],
]
const NAMES := { Page.STAGES: "Stages", Page.SPELLS: "Spells", Page.REPLAYS: "Replays" }
const NOTHING := { Page.STAGES: "No stage in ecl/stages", Page.SPELLS: "No card in ecl/cards",
		Page.REPLAYS: "None yet: S saves one, once a stage is paused or over" }
const TITLE := "IR5F_STG"
const HINT := "Up/Down: choose    Z: start"
const LIST_HINT := "Up/Down: choose    Z: play    X: back"

# Places, px from the field's top (baselines)
const TITLE_Y := 150.0
const FIRST_CHOICE_Y := 240.0
const CHOICE_STEP := 40.0   # px from a choice to the next one
const ABOUT_Y := 375.0      # the line about the chosen one
const HINT_Y := 420.0
const LIST_TITLE_Y := 70.0
const FIRST_ROW_Y := 120.0
const ROW_STEP := 28.0
const ROWS := 9              # how many are shown at once: the list scrolls
const FILE_Y := 385.0        # the chosen one's file
const REPLAY_X := 14.0       # a replay: its script from there...
const REPLAY_NAME := 18      # ...cut to this many letters, its score and date to the other side
const REPLAY_ERROR := 54    # letters: what fits in the field
const MORE := "..."          # above or below the list: it goes on
const MARKER := "> "        # before the chosen one

const SHADE := Color(0, 0, 0, 0.35)   # over the field's part of the art, so the text reads
const TEXT := Color("f4e8ff")
const CHOSEN := Color("fff2c0")
const DIM := Color(0.75, 0.7, 0.85)
const OUTLINE := 4   # px of black around the text

var chosen := 0
var current := Page.FIRST
var scripts := PackedStringArray()   # on a list: the paths; in a pack: res://ecl/packs/petals#GardenStage
var replays := {}        # path -> Replay, the ones already read
var page: Node2D   # the menu, on the field's rectangle

# Makes the menu
func _ready() -> void:
	var frame_art := Sprite2D.new()
	frame_art.centered = false
	frame_art.texture = load(ScreenLayout.FRAME)
	frame_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # painted art: smooth when scaled
	add_child(frame_art)
	page = Node2D.new()
	page.position = ScreenLayout.field_rect().position
	page.draw.connect(draw_page)
	add_child(page)
	# Back from a stage, a card or a replay: its list again, on it
	if StagePlayer.chosen_replay != "":
		open_page(Page.REPLAYS, StagePlayer.chosen_replay)
	elif StagePlayer.chosen_stage != "":
		open_page(Page.STAGES, StagePlayer.chosen_stage)
	elif SpellTest.chosen_card != "":
		open_page(Page.SPELLS, SpellTest.chosen_card)

# Every stage: the files of ecl/stages, then the packs'
static func list_stages() -> PackedStringArray:
	var found := PackedStringArray()
	var folder := ScriptFolder.find(STAGES_DIR)   # next to the exe, in an exported game
	for f in DirAccess.get_files_at(folder):
		if ECLParser.is_script_file(f):
			found.append(folder + "/" + f)
	found.sort()
	for pack in StgCompiler.list_packs():
		for stage in StgCompiler.pack_classes(pack, ["Stage"]):
			found.append("%s/%s#%s" % [ScriptFolder.packs(), pack, stage])
	return found

# Reads the keys
func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("p1_up"):
		choose(chosen - 1)
	elif Input.is_action_just_pressed("p1_down"):
		choose(chosen + 1)
	elif Input.is_action_just_pressed("p1_shoot") or Input.is_action_just_pressed("ui_accept"):
		start_chosen()
	elif current != Page.FIRST and (Input.is_action_just_pressed("p1_bomb") or Input.is_action_just_pressed("ui_cancel")):
		go_back()

# Goes to a page, on one of its scripts (the first if it isn't there)
func open_page(to: Page, script := "") -> void:
	current = to
	match to:
		Page.STAGES: scripts = list_stages()
		Page.SPELLS: scripts = SpellTest.list_cards()
		Page.REPLAYS: scripts = Replay.list_files()
		_: scripts = PackedStringArray()
	chosen = maxi(scripts.find(script), 0)
	page.queue_redraw()

# Goes to the first page, on the list it leaves
func go_back() -> void:
	var left := current
	open_page(Page.FIRST)
	for k in CHOICES.size():
		if CHOICES[k][0] == left:
			chosen = k

# Moves the choice, around from the last one to the first
func choose(index: int) -> void:
	var count := CHOICES.size() if current == Page.FIRST else scripts.size()
	chosen = posmod(index, maxi(count, 1))
	page.queue_redraw()

# Runs what's chosen
func start_chosen() -> void:
	if current == Page.FIRST:
		open_page(CHOICES[chosen][0])
	elif not scripts.is_empty():
		if current == Page.REPLAYS and read_replay(scripts[chosen]).error != "":
			return   # the list says why
		StagePlayer.chosen_stage = scripts[chosen] if current == Page.STAGES else ""
		SpellTest.chosen_card = scripts[chosen] if current == Page.SPELLS else ""
		StagePlayer.chosen_replay = scripts[chosen] if current == Page.REPLAYS else ""
		get_tree().change_scene_to_file(SPELL_TEST if current == Page.SPELLS else STAGE_PLAYER)

# Reads a replay, once
func read_replay(path: String) -> Replay:
	if not replays.has(path):
		replays[path] = Replay.load_file(path)
	return replays[path]

# Draws the menu
func draw_page() -> void:
	var width := float(ScreenLayout.FIELD_SIZE.x)
	page.draw_rect(Rect2(Vector2.ZERO, Vector2(ScreenLayout.FIELD_SIZE)), SHADE)
	if current != Page.FIRST:
		draw_list(width)
		return
	draw_centered(TITLE, TITLE_Y, UiFont.HUGE, TEXT, width)
	for k in CHOICES.size():
		var is_chosen := k == chosen
		var text: String = (MARKER if is_chosen else "") + NAMES[CHOICES[k][0]]
		draw_centered(text, FIRST_CHOICE_Y + k * CHOICE_STEP, UiFont.LARGE, CHOSEN if is_chosen else DIM, width)
	draw_centered(CHOICES[chosen][1], ABOUT_Y, UiFont.SMALL, TEXT, width)
	draw_centered(HINT, HINT_Y, UiFont.SMALL, DIM, width)

# Draws the list of a page, the chosen one kept in the middle when it scrolls
@warning_ignore("integer_division")
func draw_list(width: float) -> void:
	draw_centered(NAMES[current], LIST_TITLE_Y, UiFont.HUGE, TEXT, width)
	draw_centered(LIST_HINT, HINT_Y, UiFont.SMALL, DIM, width)
	if scripts.is_empty():
		draw_centered(NOTHING[current], FIRST_ROW_Y, UiFont.SMALL, TEXT, width)
		return
	var first := clampi(chosen - ROWS / 2, 0, maxi(scripts.size() - ROWS, 0))
	var last := mini(first + ROWS, scripts.size())
	for k in range(first, last):
		var is_chosen := k == chosen
		var y := FIRST_ROW_Y + (k - first) * ROW_STEP
		if current == Page.REPLAYS:
			draw_replay(scripts[k], y, is_chosen, width)
			continue
		var text := (MARKER if is_chosen else "") + script_name(scripts[k])
		draw_centered(text, y, UiFont.LARGE, CHOSEN if is_chosen else DIM, width)
	if first > 0:
		draw_centered(MORE, FIRST_ROW_Y - ROW_STEP, UiFont.SMALL, DIM, width)
	if last < scripts.size():
		draw_centered(MORE, FIRST_ROW_Y + ROWS * ROW_STEP - UiFont.SMALL, UiFont.SMALL, DIM, width)
	var about := ScriptFolder.built_in(scripts[chosen]).trim_prefix("res://")
	if current == Page.REPLAYS:
		var replay := read_replay(scripts[chosen])
		about = "%s, %s" % [replay.script_path.trim_prefix(ScriptFolder.BUILT_IN + "/"), StagePlayer.time_text(replay.frames)] if replay.error == "" else replay.error.left(REPLAY_ERROR)
	draw_centered(about, FILE_Y, UiFont.SMALL, TEXT, width)

# Draws a replay of the list: its script, its score, its date. Its file's name if it can't be read
func draw_replay(path: String, y: float, is_chosen: bool, width: float) -> void:
	var replay := read_replay(path)
	var color := CHOSEN if is_chosen else DIM
	var is_fine := replay.error == ""
	var name := replay.script_name() if is_fine else path.get_file()
	if name.length() > REPLAY_NAME:
		name = name.left(REPLAY_NAME - MORE.length()) + MORE
	draw_line_at((MARKER if is_chosen else "") + name, REPLAY_X, y, UiFont.SMALL, color)
	var facts := "%s   %s" % [GameScreen.with_commas(replay.score), replay.date.left(16)] if is_fine else "damaged"
	draw_line_at(facts, width - REPLAY_X - text_width(facts, UiFont.SMALL), y, UiFont.SMALL, color)

# What a list calls a script: its file, or its class in a pack
static func script_name(path: String) -> String:
	return path.get_slice("#", 1) if path.contains("#") else path.get_file().get_basename()

# Draws a line of text centered across the field, outlined
func draw_centered(text: String, y: float, size: int, color: Color, width: float) -> void:
	if text_width(text, size) > width:
		size = UiFont.SMALL   # too long for the field
	draw_line_at(text, (width - text_width(text, size)) / 2.0, y, size, color)

func text_width(text: String, size: int) -> float:
	return UiFont.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

# Draws a line of text from x, outlined
func draw_line_at(text: String, x: float, y: float, size: int, color: Color) -> void:
	var font := UiFont.font()
	page.draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE, Color.BLACK)
	page.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
