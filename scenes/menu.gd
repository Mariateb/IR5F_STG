extends Node2D

# The first scene: choose what to run. Up / down to choose, shoot (Z) or Enter
# to start. "Stages" and "Spells" each open a list: every stage or card of
# ecl/, then the packs'. "Replays": the ones saved, the last one first.
# A stage opens a page to choose how to play it (SetupPage). "Options": OptionsPage.
# Bomb (X) or Esc goes back. Drawn over the screen art
# (ScreenLayout.FRAME), like the other scenes, the menu itself where the field goes.

const STAGES_DIR := "res://ecl/stages"
const STAGE_PLAYER := "res://scenes/stage_player.tscn"
const SPELL_TEST := "res://scenes/spell_test.tscn"

enum Page { FIRST, STAGES, SPELLS, REPLAYS, SETUP, OPTIONS }

# The first page: [the list it opens, a line about it]
const CHOICES := [
	[Page.STAGES, "Plays a stage of ecl/stages or of a pack"],
	[Page.SPELLS, "Tests a card of ecl/cards or of a pack, F1 for the keys"],
	[Page.REPLAYS, "Watches a game you saved"],
	[Page.OPTIONS, "Volume, keys, gamepad, window"],
]
const NAMES := { Page.STAGES: "Stages", Page.SPELLS: "Spells", Page.REPLAYS: "Replays", Page.OPTIONS: "Options" }
const NOTHING := { Page.STAGES: "No stage in ecl/stages", Page.SPELLS: "No card in ecl/cards",
		Page.REPLAYS: "None yet: pause a stage to save one" }
const TITLE := "IR5F_STG"
const HINT := "Up/Down: choose    {shoot}: start"
const LIST_HINT := "Up/Down: choose    {shoot}: play    {bomb}: back"

# Places, px from the field's top (baselines)
const TITLE_Y := 150.0
const FIRST_CHOICE_Y := 220.0
const CHOICE_STEP := 38.0   # px from a choice to the next one
const ABOUT_Y := 375.0      # the line about the chosen one
const HINT_Y := 420.0
const LIST_TITLE_Y := 70.0
const FIRST_ROW_Y := 120.0
const ROW_STEP := 28.0
const FILE_Y := 385.0        # the chosen one's file
const SPELL_NAME := 30       # a card's name too
const REPLAY_NAME := 18      # a replay's script is cut to this many letters
const REPLAY_ERROR := 54    # letters: what fits in the field

const SHADE := Color(0, 0, 0, 0.35)   # over the field's part of the art, so the text reads

var current := Page.FIRST
var scripts := PackedStringArray()   # on a list: the paths; in a pack: res://ecl/packs/petals#GardenStage
var scores := Scores.new()
var replays := {}        # path -> Replay, the ones already read
var page: Node2D   # the menu, on the field's rectangle
var list := MenuList.new()
var setup := SetupPage.new()
var options := OptionsPage.new()

# Makes the menu
func _ready() -> void:
	Options.start()
	var frame_art := Sprite2D.new()
	frame_art.centered = false
	frame_art.texture = load(ScreenLayout.FRAME)
	frame_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # painted art: smooth when scaled
	add_child(frame_art)
	page = Node2D.new()
	page.position = ScreenLayout.field_rect().position
	page.draw.connect(draw_page)
	add_child(page)
	page.add_child(list)
	page.add_child(setup)
	page.add_child(options)
	options.visible = false
	options.left.connect(go_back)
	setup.started.connect(play_stage)
	setup.left.connect(func(): open_page(Page.STAGES, setup.stage))
	open_page(Page.FIRST)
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
	if current == Page.SETUP:
		setup.read_keys()
		return
	if current == Page.OPTIONS:
		options.read_keys()
		return
	var before := list.chosen
	match list.read_keys():
		MenuList.Pressed.PICK: start_chosen()
		MenuList.Pressed.BACK: go_back()
	if list.chosen != before:
		page.queue_redraw()   # the line about it

# Goes to a page, on one of its scripts (the first if it isn't there)
func open_page(to: Page, script := "") -> void:
	current = to
	match to:
		Page.STAGES: scripts = list_stages()
		Page.SPELLS:
			scripts = SpellTest.list_cards()
			scores = Scores.load_file()
		Page.REPLAYS: scripts = Replay.list_files()
		_: scripts = PackedStringArray()
	list.visible = to != Page.SETUP and to != Page.OPTIONS
	setup.visible = to == Page.SETUP
	if to == Page.SETUP:
		setup.open(script)
	elif to == Page.OPTIONS:
		options.open()
	else:
		list.top = FIRST_CHOICE_Y if to == Page.FIRST else FIRST_ROW_Y
		list.step = CHOICE_STEP if to == Page.FIRST else ROW_STEP
		list.show_rows(CHOICES.size() if to == Page.FIRST else scripts.size(), row_text, maxi(scripts.find(script), 0))
	page.queue_redraw()

# Goes to the first page, on the list it leaves
func go_back() -> void:
	if current == Page.FIRST:
		return
	var left := current
	open_page(Page.FIRST)
	for k in CHOICES.size():
		if CHOICES[k][0] == left:
			list.choose(k)

# Opens or runs what's chosen
func start_chosen() -> void:
	if current == Page.FIRST:
		open_page(CHOICES[list.chosen][0])
		return
	if scripts.is_empty():
		return
	var script := scripts[list.chosen]
	match current:
		Page.STAGES:
			open_page(Page.SETUP, script)
		Page.SPELLS:
			run(SPELL_TEST, "", script, "")
		Page.REPLAYS:
			if read_replay(script).error == "":   # else the list says why
				run(STAGE_PLAYER, "", "", script)

# Plays the stage of the setup page
func play_stage(start: Dictionary) -> void:
	StagePlayer.chosen_start = start
	run(STAGE_PLAYER, setup.stage, "", "")

# Leaves for a scene. The menu opens on the one that isn't "" when it's back
func run(scene: String, stage: String, card: String, replay: String) -> void:
	StagePlayer.chosen_stage = stage
	SpellTest.chosen_card = card
	StagePlayer.chosen_replay = replay
	get_tree().change_scene_to_file(scene)

# Reads a replay, once
func read_replay(path: String) -> Replay:
	if not replays.has(path):
		replays[path] = Replay.load_file(path)
	return replays[path]

# A row of the list: a page, a script, or a replay with its score and its date
func row_text(k: int) -> Array:
	match current:
		Page.FIRST: return [NAMES[CHOICES[k][0]], ""]
		Page.SPELLS:
			var count := scores.spell_count(scripts[k])   # captured / tries
			return [MenuList.cut(ScriptFolder.name_of(scripts[k]), SPELL_NAME), "%d / %d" % count if count[1] > 0 else "-"]
		Page.REPLAYS:
			var replay := read_replay(scripts[k])
			if replay.error != "":
				return [MenuList.cut(scripts[k].get_file(), REPLAY_NAME), "damaged"]
			return [MenuList.cut(replay.script_name(), REPLAY_NAME), "%s   %s" % [GameScreen.with_commas(replay.score), replay.date.left(16)]]
	return [ScriptFolder.name_of(scripts[k]), ""]

# Draws what's around the list
func draw_page() -> void:
	page.draw_rect(Rect2(Vector2.ZERO, Vector2(ScreenLayout.FIELD_SIZE)), SHADE)
	if not list.visible:
		return
	if current == Page.FIRST:
		MenuList.draw_centered(page, TITLE, TITLE_Y, UiFont.HUGE, MenuList.TEXT)
		MenuList.draw_centered(page, CHOICES[list.chosen][1], ABOUT_Y, UiFont.SMALL, MenuList.TEXT)
		MenuList.draw_centered(page, Options.with_keys(HINT), HINT_Y, UiFont.SMALL, MenuList.DIM)
		return
	MenuList.draw_centered(page, NAMES[current], LIST_TITLE_Y, UiFont.HUGE, MenuList.TEXT)
	MenuList.draw_centered(page, Options.with_keys(LIST_HINT), HINT_Y, UiFont.SMALL, MenuList.DIM)
	if scripts.is_empty():
		MenuList.draw_centered(page, NOTHING[current], FIRST_ROW_Y, UiFont.SMALL, MenuList.TEXT)
		return
	var about := ScriptFolder.built_in(scripts[list.chosen]).trim_prefix("res://")
	if current == Page.REPLAYS:
		var replay := read_replay(scripts[list.chosen])
		about = "%s, %s" % [replay.script_path.trim_prefix(ScriptFolder.BUILT_IN + "/"), StagePlayer.time_text(replay.frames)] if replay.error == "" else replay.error.left(REPLAY_ERROR)
	MenuList.draw_centered(page, about, FILE_Y, UiFont.SMALL, MenuList.TEXT)
