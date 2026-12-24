extends RefCounted
class_name Scores

# ---------------------------------------------------------------------------
# What the player did, kept in a file (PATH):
#   best     the best score of a stage, for each difficulty, character and shot type
#   stages   stage -> card -> [times captured, tries]
#   spells   card of the spell test -> [times captured, tries]
#
# Anyone can edit the file: a replay is the proof of a score. A damaged one is
# set aside under another name, and one made by a newer engine isn't touched.
#
#   var scores := Scores.load_file()
#   scores.best_score("res://ecl/stages/my_stage.ir5f", 1, "reimu", 0)
#   Scores.add_stage(...)   # reads the file again, adds to it, writes it
# ---------------------------------------------------------------------------

const PATH := "user://scores.json"
const FORMAT := 1
const PARTS := ["best", "stages", "spells"]
const MOST := 1 << 53   # JSON's numbers can't hold more

static var path := PATH   # another game can keep its own

var data := {}
var is_damaged := false
var is_newer := false

# The file, empty if there's none yet
static func load_file() -> Scores:
	var scores := Scores.new()
	scores.data = SavedFile.read(path)
	if scores.data.is_empty():
		scores.is_damaged = FileAccess.file_exists(path)
	elif SavedFile.read_int(scores.data, "format", FORMAT + 1, MOST, 0) > 0:
		scores.is_newer = true
	elif SavedFile.read_int(scores.data, "format", FORMAT, FORMAT, 0) == 0 or PARTS.any(func(part): return not scores.data.get(part) is Dictionary):
		scores.is_damaged = true
	if scores.is_damaged or scores.is_newer or scores.data.is_empty():
		scores.data = { "format": FORMAT, "best": {}, "stages": {}, "spells": {} }
	return scores

# Writes it, false if it can't
func write() -> bool:
	if is_newer:
		push_warning("The scores of %s were made by a newer version: nothing is added" % path)
		return false
	if is_damaged and not set_aside():
		return false
	if not SavedFile.write(path, data):
		push_warning("The scores can't be written in %s" % path)
		return false
	return true

# Gives a damaged file another name
func set_aside() -> bool:
	var number := 1
	while FileAccess.file_exists(aside_path(number)):
		number += 1
	if DirAccess.rename_absolute(path, aside_path(number)) != OK:
		push_warning("The scores of %s are damaged, and can't be set aside: nothing is added" % path)
		return false
	push_warning("The scores of %s were damaged: they're in %s now" % [path, aside_path(number)])
	is_damaged = false
	return true

static func aside_path(number: int) -> String:
	return "%s.damaged%d.json" % [path.get_basename(), number]

# ---------------------------------------------------------------------------
# Best scores
# ---------------------------------------------------------------------------

static func best_key(stage: String, level: int, character: String, shot_type: int) -> String:
	return "%s | %d | %s | %d" % [ScriptFolder.built_in(stage), level, character, shot_type]

# The best score, 0 if there's none
func best_score(stage: String, level: int, character: String, shot_type: int) -> int:
	var found: Variant = data.best.get(best_key(stage, level, character, shot_type))
	return SavedFile.read_int(found, "score", 0, MOST, 0) if found is Dictionary else 0

# Whether it was made with other files of the stage. version: load_version
func is_older(stage: String, level: int, character: String, shot_type: int, version: String) -> bool:
	var found: Variant = data.best.get(best_key(stage, level, character, shot_type))
	return found is Dictionary and str(found.get("version")) != version

# Loads a stage, and tells its files as they are now from what they were. "" if it has mistakes
static func load_version(stage: String) -> String:
	var others := ECLScripts.read_files   # the character's aren't the stage's
	ECLScripts.read_files = {}
	var id := ECLParser.load_ecl(stage)
	var files := ECLScripts.read_files.duplicate()
	ECLScripts.read_files.merge(others)
	files.sort()
	return str(files).md5_text() if id != -1 else ""

# ---------------------------------------------------------------------------
# Cards
# ---------------------------------------------------------------------------

# [times captured, tries] of a card of the spell test
func spell_count(card: String) -> Array:
	return read_count(data.spells, ScriptFolder.built_in(card))

# [how many of its cards were captured once, how many were seen] of a stage
func stage_cards(stage: String) -> Array:
	var cards: Variant = data.stages.get(ScriptFolder.built_in(stage))
	if not cards is Dictionary:
		return [0, 0]
	var counts: Array = cards.keys().map(func(card): return read_count(cards, card)).filter(func(c): return c[1] > 0)
	return [counts.filter(func(c): return c[0] > 0).size(), counts.size()]

static func read_count(counts: Dictionary, key: String) -> Array:
	var found: Variant = counts.get(key)
	if not found is Array or found.size() != 2:
		return [0, 0]
	var both := { "captured": found[0], "tries": found[1] }
	var tries := SavedFile.read_int(both, "tries", 0, MOST, 0)
	return [SavedFile.read_int(both, "captured", 0, tries, 0), tries]

static func add_count(counts: Dictionary, key: String, is_captured: bool) -> void:
	var count := read_count(counts, key)
	counts[key] = [count[0] + int(is_captured), count[1] + 1]

# ---------------------------------------------------------------------------
# Adding a game
# ---------------------------------------------------------------------------

# A game of a stage. is_whole: played to its end, its score counts
static func add_stage(played: Replay, record: RunRecord, version: String, is_whole: bool) -> void:
	var stage := ScriptFolder.built_in(played.script_path)
	var scores := load_file()
	var best := scores.best_score(stage, played.level, played.character, played.shot_type)
	var is_best := is_whole and record.score > best
	if record.cards.is_empty() and not is_best:
		return
	if is_best:
		scores.data.best[best_key(stage, played.level, played.character, played.shot_type)] = { "score": record.score, "version": version }
	if not record.cards.is_empty():
		if not scores.data.stages.get(stage) is Dictionary:
			scores.data.stages[stage] = {}
		for card in record.cards:
			add_count(scores.data.stages[stage], card[0], card[1])
	scores.write()

# The tries of a card in the spell test
static func add_spell(card: String, record: RunRecord) -> void:
	if record.cards.is_empty():
		return
	var scores := load_file()
	for tried in record.cards:
		add_count(scores.data.spells, ScriptFolder.built_in(card), tried[1])
	scores.write()
