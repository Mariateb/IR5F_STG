extends Node2D

# The first scene: choose what to run. Up / down to choose, shoot (Z) or Enter
# to start. "Stages" and "Spells" each open a list: every stage or card of
# ecl/, then the packs'; bomb (X) or Esc goes back. Drawn over the screen art
# (ScreenLayout.FRAME), like the other scenes, the menu itself where the field goes.

const STAGES_DIR := "res://ecl/stages"
const STAGE_PLAYER := "res://scenes/stage_player.tscn"
const SPELL_TEST := "res://scenes/spell_test.tscn"

enum Page { FIRST, STAGES, SPELLS }

# The first page: [the list it opens, a line about it]
const CHOICES := [
	[Page.STAGES, "Plays a stage of ecl/stages or of a pack"],
	[Page.SPELLS, "Tests a card of ecl/cards or of a pack, F1 for the keys"],
]
const NAMES := { Page.STAGES: "Stages", Page.SPELLS: "Spells" }
const NOTHING := { Page.STAGES: "No stage in ecl/stages", Page.SPELLS: "No card in ecl/cards" }
const TITLE := "IR5F_STG"
const HINT := "Up/Down: choose    Z: start"
const LIST_HINT := "Up/Down: choose    Z: play    X: back"

# Places, px from the field's top (baselines)
const TITLE_Y := 150.0
const FIRST_CHOICE_Y := 240.0
const CHOICE_STEP := 40.0   # px from a choice to the next one
const ABOUT_Y := 340.0      # the line about the chosen one
const HINT_Y := 420.0
const LIST_TITLE_Y := 70.0
const FIRST_ROW_Y := 120.0
const ROW_STEP := 28.0
const ROWS := 9              # how many are shown at once: the list scrolls
const FILE_Y := 385.0        # the chosen one's file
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
	# Back from a stage or a card: its list again, on it
	if StagePlayer.chosen_stage != "":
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
		var is_stage := current == Page.STAGES
		StagePlayer.chosen_stage = scripts[chosen] if is_stage else ""
		SpellTest.chosen_card = "" if is_stage else scripts[chosen]
		get_tree().change_scene_to_file(STAGE_PLAYER if is_stage else SPELL_TEST)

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
		var text := (MARKER if is_chosen else "") + script_name(scripts[k])
		draw_centered(text, FIRST_ROW_Y + (k - first) * ROW_STEP, UiFont.LARGE, CHOSEN if is_chosen else DIM, width)
	if first > 0:
		draw_centered(MORE, FIRST_ROW_Y - ROW_STEP, UiFont.SMALL, DIM, width)
	if last < scripts.size():
		draw_centered(MORE, FIRST_ROW_Y + ROWS * ROW_STEP - UiFont.SMALL, UiFont.SMALL, DIM, width)
	draw_centered(ScriptFolder.built_in(scripts[chosen]).trim_prefix("res://"), FILE_Y, UiFont.SMALL, TEXT, width)

# What a list calls a script: its file, or its class in a pack
static func script_name(path: String) -> String:
	return path.get_slice("#", 1) if path.contains("#") else path.get_file().get_basename()

# Draws a line of text centered across the field, outlined
func draw_centered(text: String, y: float, size: int, color: Color, width: float) -> void:
	var font := UiFont.font()
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size = UiFont.SMALL   # too long for the field
	var x := (width - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) / 2.0
	page.draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE, Color.BLACK)
	page.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
