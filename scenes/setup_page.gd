extends Node2D
class_name SetupPage

# How to play a stage: a page of the menu. Up / down to choose a row, left /
# right to change it. The choices are remembered in a file (SETTINGS), for
# every stage. The menu calls read_keys() each frame.
# A stage with sections can be practised from one of them: this isn't remembered.

signal started(start: Dictionary)   # play it: start is StagePlayer.chosen_start
signal left                         # back to the list

const SETTINGS := "user://settings.json"
const DIFFICULTIES := ["EASY", "NORMAL", "HARD", "LUNATIC"]
const USUAL_LEVEL := 1
const HINT := "Left/Right: change    {shoot}: start    {bomb}: back"

# Places, px from the field's top (baselines)
const TITLE_Y := 90.0
const FIRST_ROW_Y := 180.0
const SIDE := 60.0
const BEST_Y := 122.0
const CARDS_Y := 140.0
const ABOUT_Y := 340.0
const HINT_Y := 420.0
const ABOUT_LETTERS := 54   # what fits in the field
const VALUE_LETTERS := 18   # a value is cut to this many

enum Row { LEVEL, CHARACTER, SHOT_TYPE, SECTION, POWER, START }

static var settings_path := SETTINGS   # another game can keep its own

var stage := ""
var level := USUAL_LEVEL
var ids := PackedStringArray()   # the characters
var character := 0               # which of them
var shot_type := 0
var characters := {}             # id -> Character, the ones already read
var sections := PackedStringArray()   # where it can start: "" = its beginning, then its sections
var section := 0                 # which of them
var has_difficulty := true       # false: the stage is the same on all of them (Stage.has_difficulty)
var full_power := true           # from a section: what came before would have given it
var scores := Scores.new()
var version := ""                # the stage's files, for the scores
var rows := []                   # the ones shown
var list := MenuList.new()

func _ready() -> void:
	list.top = FIRST_ROW_Y
	list.side = SIDE
	add_child(list)

# Opens the page for a stage, on "Start"
func open(p_stage: String) -> void:
	stage = p_stage
	characters.clear()
	ids = Character.list_ids()
	if ids.is_empty():
		ids = [Character.DEFAULT_ID]
	recall()
	ECLScripts.clear()   # the stage may have changed
	version = Scores.load_version(stage)
	sections = list_sections(stage)
	has_difficulty = not ECLScripts.has_option(ECLParser.load_ecl(stage), "NO_DIFFICULTY")
	scores = Scores.load_file()
	section = 0
	full_power = true
	show_rows(Row.START)
	queue_redraw()

# Where a stage can start, in the order it's written
static func list_sections(path: String) -> PackedStringArray:
	var found := PackedStringArray([""])
	var id := ECLParser.load_ecl(path)
	if id != -1:   # else playing it says what's wrong
		for name in ECLScripts.script_sections[id]:
			if not name in found:
				found.append(name)
	return found

# Shows the rows that make sense now, on one of them
func show_rows(on: Row) -> void:
	rows = [Row.CHARACTER, Row.SHOT_TYPE]
	if has_difficulty:
		rows.push_front(Row.LEVEL)
	if sections.size() > 1:
		rows.append(Row.SECTION)
	if section > 0:
		rows.append(Row.POWER)
	rows.append(Row.START)
	list.show_rows(rows.size(), row_text, rows.find(on))

# The difficulty to play, the usual one when the stage has none: one best score
func played_level() -> int:
	return level if has_difficulty else USUAL_LEVEL

# The choices of the last time, the usual ones where the file makes no sense
func recall() -> void:
	var saved := SavedFile.read(settings_path)
	level = SavedFile.read_int(saved, "level", 0, DIFFICULTIES.size() - 1, USUAL_LEVEL)
	var id: Variant = saved.get("character")
	character = ids.find(id) if id is String else -1
	if character == -1:
		character = maxi(ids.find(Character.DEFAULT_ID), 0)
		shot_type = 0
	else:
		shot_type = SavedFile.read_int(saved, "shot_type", 0, shot_types().size() - 1, 0)

# Keeps them for the next time
func remember() -> void:
	var saved := SavedFile.read(settings_path)
	saved.merge({ "level": level, "character": ids[character], "shot_type": shot_type }, true)
	if not SavedFile.write(settings_path, saved):
		push_warning("The choices can't be written in %s" % settings_path)

# The chosen character
func current_character() -> Character:
	var id := ids[character]
	if not characters.has(id):
		characters[id] = Character.load_id(id)
	return characters[id]

# The names of its shot types
func shot_types() -> PackedStringArray:
	var names := current_character().shot_types
	return names if not names.is_empty() else PackedStringArray(["Default"])

# Does what was just pressed
func read_keys() -> void:
	match list.read_keys():
		MenuList.Pressed.PICK: start()
		MenuList.Pressed.LEFT: change(-1)
		MenuList.Pressed.RIGHT: change(1)
		MenuList.Pressed.BACK:
			remember()
			left.emit()

# Changes the chosen row, around from the last value to the first
func change(by: int) -> void:
	match rows[list.chosen]:
		Row.LEVEL:
			level = posmod(level + by, DIFFICULTIES.size())
		Row.CHARACTER:
			if ids.size() > 1:
				character = posmod(character + by, ids.size())
				shot_type = 0
		Row.SHOT_TYPE:
			shot_type = posmod(shot_type + by, shot_types().size())
		Row.SECTION:
			section = posmod(section + by, sections.size())
			show_rows(Row.SECTION)
		Row.POWER:
			full_power = not full_power
	list.queue_redraw()
	queue_redraw()

# Plays the stage, from any row. Not with a character that can't be read: the page says why
func start() -> void:
	if current_character().error != "":
		return
	remember()
	started.emit({ "level": played_level(), "character": ids[character], "shot_type": shot_type,
			"start_section": sections[section], "full_power": section > 0 and full_power })

# A row, as the list shows it
func row_text(k: int) -> Array:
	match rows[k]:
		Row.LEVEL: return ["Difficulty", "< %s >" % DIFFICULTIES[level]]
		Row.CHARACTER: return ["Character", "< %s >" % (current_character().name if current_character().error == "" else ids[character])]
		Row.SHOT_TYPE: return ["Shot type", "< %s >" % shot_types()[shot_type]]
		Row.SECTION: return ["Start from", "< %s >" % (MenuList.cut(sections[section], VALUE_LETTERS) if section > 0 else "the beginning")]
		Row.POWER: return ["Power", "< %s >" % ("full" if full_power else "usual")]
	return ["Start", ""]

# The best score for what's chosen, and the stage's cards
func score_lines() -> Array:
	if section > 0:
		return ["Practice: the score isn't kept", ""]
	var id := ids[character]
	var best := scores.best_score(stage, played_level(), id, shot_type)
	var line := "Best  " + (GameScreen.with_commas(best) if best > 0 else "none yet")
	if best > 0 and scores.is_older(stage, played_level(), id, shot_type, version):
		line += "  (older version)"
	var cards := scores.stage_cards(stage)
	return [line, "Cards captured  %d of the %d seen" % cards if cards[1] > 0 else ""]

func _draw() -> void:
	MenuList.draw_centered(self, ScriptFolder.name_of(stage), TITLE_Y, UiFont.HUGE, MenuList.TEXT)
	var lines := score_lines()
	MenuList.draw_centered(self, lines[0], BEST_Y, UiFont.SMALL, MenuList.CHOSEN)
	MenuList.draw_centered(self, lines[1], CARDS_Y, UiFont.SMALL, MenuList.TEXT)
	var about := current_character().error
	MenuList.draw_centered(self, MenuList.cut(about if about != "" else current_character().title, ABOUT_LETTERS), ABOUT_Y, UiFont.SMALL, MenuList.TEXT)
	MenuList.draw_centered(self, Options.with_keys(HINT), HINT_Y, UiFont.SMALL, MenuList.DIM)
