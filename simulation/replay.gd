extends RefCounted
class_name Replay

# ---------------------------------------------------------------------------
# A game that can be watched again: how it started, and the buttons of every
# frame. The same start and the same buttons give the same game.
#
# Playing:
#   var replay := Replay.new()
#   replay.script_path = "res://ecl/stages/my_stage.ir5f"   # and the other settings
#   var game := replay.make_game()
#   replay.start_script(game)
#   ...every frame:  game.step(input), then replay.add(input, game)
#   replay.save(game)                        # a file in FOLDER
# Watching:
#   var replay := Replay.load_file(path)     # replay.error: what's wrong with it
#   ...the same start, then replay.list_changes(): what isn't as it was
#   ...every frame:  game.step(replay.next_input()), then replay.check(game)
#
# A replay comes from someone else: it's read as text, number by number, and
# never as code. The only file it chooses is a script of ecl/ or a character of
# character/ (is_allowed). The names in `files` are only shown, never opened.
# ---------------------------------------------------------------------------

const FORMAT := 1             # raise it when what's in the file changes
const FOLDER := "user://replays"
const EXTENSION := "ir5r"
const HASH_EVERY := 600       # frames between two hashes of the state
const MAX_FRAMES := 60 * 60 * 60 * 3   # 3 hours: it ends there
const MAX_BYTES := 1 << 22    # of a file
const MAX_NAME := 200         # letters of a path or a date
const BUTTONS := PlayerState.IN_UP | PlayerState.IN_DOWN | PlayerState.IN_LEFT | PlayerState.IN_RIGHT \
		| PlayerState.IN_SHOT | PlayerState.IN_FOCUS | PlayerState.IN_BOMB | PlayerState.IN_CHARGE | PlayerState.IN_CONTINUE
const MAX_HASH := 0xFFFFFFFF

# The boss a card is played on
const CARD_BOSS := Vector2i(192 * GameBoard.UNIT, -32 * GameBoard.UNIT)
const CARD_BOSS_HP := 500
const CARD_BOSS_RADIUS := 10 * GameBoard.UNIT

# --- How it starts ---
var script_path := ""              # the stage or the card, as if it was in res://ecl
var is_card := false
var section := ""             # the stage starts there, "" = its beginning
var show_stage := ""          # a card only: a stage played behind it for its background
var random_seed := 1
var level := 0
var character := Character.DEFAULT_ID
var shot_type := 0
var power := -1               # at the start, -1 = the usual one
var infinite_lives := false
var never_hit := false

# --- What happens ---
var buttons := PackedInt32Array()   # these buttons...
var lengths := PackedInt32Array()   # ...for this many frames
var frames := 0
var hashes := PackedInt64Array()    # of the state, every HASH_EVERY frames
var end_hash := 0             # and at the end
var score := 0

# --- What it was made with ---
var engine := engine_version()
var date := ""
var files := {}               # path -> fingerprint (ECLScripts.read_files)

var error := ""               # "" = it can be played
var is_closed := false        # playing: it already has its end
var run := 0                  # watching: which buttons...
var run_left := 0             # ...for how many more frames
var watched := 0              # frames

# ---------------------------------------------------------------------------
# The game
# ---------------------------------------------------------------------------

# The game as it starts, its script not started yet. Every script is read again
func make_game() -> GameState:
	ECLScripts.clear()
	var game := GameState.new(random_seed, PlayerState.new(Character.load_id(character, shot_type)))
	game.enemies.level = level
	game.player.infinite_lives = infinite_lives
	game.player.never_hit = never_hit
	if power >= 0:
		game.player.power = power
	return game

# Starts the stage or the card, false if it can't
func start_script(game: GameState) -> bool:
	if not is_card:
		if not game.enemies.start_stage(script_path):
			return false
		if power < 0 and ECLScripts.has_option(ECLParser.load_ecl(script_path), "FULL_POWER"):
			game.player.power = PlayerState.MAX_POWER
		return section == "" or game.skip_to(section)
	if show_stage != "":
		game.enemies.start_stage(show_stage)
	var id := ECLParser.load_ecl(script_path)
	if id == -1:
		return false
	var boss := game.enemies.spawn(CARD_BOSS, CARD_BOSS_HP, Math.DOWN, CARD_BOSS_RADIUS, 0, true)
	game.enemies.set_ecl_script(boss, id)
	return true

# ---------------------------------------------------------------------------
# Playing
# ---------------------------------------------------------------------------

# Notes a frame that was just played
func add(input: int, game: GameState) -> void:
	if is_closed:
		return
	if not buttons.is_empty() and buttons[-1] == input:
		lengths[-1] += 1
	else:
		buttons.append(input)
		lengths.append(1)
	frames += 1
	if frames % HASH_EVERY == 0:
		hashes.append(game.state_hash())
	if frames == MAX_FRAMES:
		close(game)

# It ends there, even if the game goes on
func close(game: GameState) -> void:
	note_end(game)
	is_closed = true

func note_end(game: GameState) -> void:
	end_hash = game.state_hash()
	score = game.player.score

# Saves it in FOLDER. Its path, or "" (then `error` says why)
func save(game: GameState) -> String:
	error = ""
	script_path = ScriptFolder.built_in(script_path)
	if frames == 0:
		error = "nothing was played yet"
	elif not is_allowed(script_path) or (show_stage != "" and not is_allowed(show_stage)):
		error = "only the scripts of ecl/ have replays"
	if error != "":
		return ""
	if not is_closed:
		note_end(game)
	files = list_used()
	date = Time.get_datetime_string_from_system(false, true)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var name := "%s/%s %s" % [FOLDER, script_name(), date.replace(":", ".")]
	var path := "%s.%s" % [name, EXTENSION]
	var number := 2
	while FileAccess.file_exists(path):
		path = "%s (%d).%s" % [name, number, EXTENSION]
		number += 1
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(to_text()):
		error = "the file can't be written (%s)" % error_string(FileAccess.get_open_error() if file == null else file.get_error())
		return ""
	return path

# What a list calls it
func script_name() -> String:
	return ScriptFolder.name_of(script_path)

# The version of the engine this is
static func engine_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))

# ---------------------------------------------------------------------------
# Watching
# ---------------------------------------------------------------------------

# From the beginning
func rewind() -> void:
	run = 0
	run_left = lengths[0] if not lengths.is_empty() else 0
	watched = 0

func is_over() -> bool:
	return watched >= frames

# The buttons of the next frame
func next_input() -> int:
	while run_left == 0:
		run += 1
		run_left = lengths[run]
	run_left -= 1
	watched += 1
	return buttons[run]

# After a frame: is it still the game that was recorded?
func check(game: GameState) -> bool:
	if watched % HASH_EVERY == 0:
		@warning_ignore("integer_division")
		if hashes[watched / HASH_EVERY - 1] != game.state_hash():
			return false
	return watched < frames or (end_hash == game.state_hash() and score == game.player.score)

# What the game is made of: the files read, and the numbers of the sounds and
# images, which are in the game's state
static func list_used() -> Dictionary:
	var used := ECLScripts.read_files.duplicate()
	var numbers := []
	for kind in AssetList.PREFIXES.values():
		var names := AssetList.table(kind)
		numbers.append([kind, names.keys(), names.values()])
	numbers.append([BulletCatalog.HITBOX, BulletCatalog.EDGE])   # the project's bullets
	used[AssetList.PATH] = str(numbers).md5_text()
	return used

# What isn't as it was when it was made, a line for each. Once its script is started
func list_changes() -> PackedStringArray:
	var changes := PackedStringArray()
	if engine != engine_version():
		changes.append("made with v%s, this is v%s" % [engine, engine_version()])
	var now := list_used()
	for path: String in files:
		if not now.has(path):
			changes.append("%s isn't used anymore" % path.get_file())
		elif now[path] != files[path]:
			changes.append("%s has changed" % path.get_file())
	for path: String in now:
		if not files.has(path):
			changes.append("%s is new" % path.get_file())
	return changes

# ---------------------------------------------------------------------------
# The file
# ---------------------------------------------------------------------------

# The file's text: JSON. The big numbers are texts: JSON's have 53 bits
func to_text() -> String:
	var runs := PackedStringArray()   # "17x40": buttons 17 for 40 frames
	for k in buttons.size():
		runs.append("%dx%d" % [buttons[k], lengths[k]])
	return only_ascii(JSON.stringify({
		"format": FORMAT, "engine": engine, "date": date,
		"script": script_path, "is_card": is_card, "section": section, "show_stage": show_stage,
		"seed": str(random_seed), "level": level, "character": character, "shot_type": shot_type,
		"power": power, "infinite_lives": infinite_lives, "never_hit": never_hit,
		"score": str(score), "frames": frames, "hashes": Array(hashes), "end_hash": end_hash,
		"files": files, "buttons": " ".join(runs),
	}, "\t", false))

# The other letters as JSON writes them with ASCII only: \u00e9
static func only_ascii(text: String) -> String:
	var parts := PackedStringArray()
	for k in text.length():
		var c := text.unicode_at(k)
		if c > 0xFFFF:   # in two halves
			parts.append("\\u%04x\\u%04x" % [0xD800 + ((c - 0x10000) >> 10), 0xDC00 + ((c - 0x10000) & 0x3FF)])
		else:
			parts.append(text[k] if c < 127 else "\\u%04x" % c)
	return "".join(parts)

# Reads a file of someone. Always a Replay: its `error` says if it can't be played
static func load_file(path: String) -> Replay:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return refuse("the file can't be opened (%s)" % error_string(FileAccess.get_open_error()))
	if file.get_length() > MAX_BYTES:
		return refuse("the file is too big")
	return from_bytes(file.get_buffer(file.get_length()))

static func from_bytes(bytes: PackedByteArray) -> Replay:
	for b in bytes:
		if b > 126 or b < 9:   # only_ascii writes nothing else
			return refuse("it isn't a replay, or it's damaged")
	return from_text(bytes.get_string_from_ascii())

static func refuse(why: String) -> Replay:
	var replay := Replay.new()
	replay.error = why
	return replay

static func from_text(text: String) -> Replay:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary or not json.data.has("format"):
		return refuse("it isn't a replay, or it's damaged")
	var replay := Replay.new()
	replay.read(json.data)
	return replay

# Takes the values of the file, each one checked. `error` is the first problem
func read(data: Dictionary) -> void:
	var format := read_int(data, "format", 1, 1 << 30)
	if error == "" and format > FORMAT:
		error = "it was made with a newer version of the engine"
		return
	engine = read_name(data, "engine")
	date = read_name(data, "date")
	script_path = read_name(data, "script")
	is_card = read_bool(data, "is_card")
	section = read_name(data, "section")
	show_stage = read_name(data, "show_stage")
	random_seed = read_big(data, "seed")
	level = read_int(data, "level", 0, 3)
	character = read_name(data, "character")
	shot_type = read_int(data, "shot_type", 0, 999)
	power = read_int(data, "power", -1, PlayerState.MAX_POWER)
	infinite_lives = read_bool(data, "infinite_lives")
	never_hit = read_bool(data, "never_hit")
	score = read_big(data, "score")
	end_hash = read_int(data, "end_hash", 0, MAX_HASH)
	var total := read_int(data, "frames", 1, MAX_FRAMES)
	read_files(data.get("files"))
	if error != "":
		return
	if not is_allowed(script_path) or (show_stage != "" and not is_allowed(show_stage)):
		error = "it asks for a file outside of ecl/"
	elif not character in Character.list_ids():
		error = "there's no character '%s'" % character
	elif not script_exists(script_path) or (show_stage != "" and not script_exists(show_stage)):
		error = "%s isn't there" % script_path.trim_prefix("res://")
	else:
		read_buttons(data.get("buttons"), total)
		read_hashes(data.get("hashes"))
	rewind()

func damaged(what: String) -> void:
	if error == "":
		error = "it's damaged (%s)" % what

func read_int(data: Dictionary, key: String, least: int, most: int) -> int:
	var value: Variant = data.get(key)
	if (value is float or value is int) and value >= least and value <= most and value == floor(value):
		return int(value)
	damaged(key)
	return 0

# A number of 64 bits, written as a text
func read_big(data: Dictionary, key: String) -> int:
	var value: Variant = data.get(key)
	if value is String and is_big(value):
		return value.to_int()
	damaged(key)
	return 0

# Test for a number of 64 bits as str() writes it. Compared as a text: Godot
# complains when it reads one that's too big
static func is_big(text: String) -> bool:
	var digits := text.trim_prefix("-")
	if not is_digits(digits) or (digits[0] == "0" and text != "0"):
		return false
	var most := "9223372036854775807" if digits == text else "9223372036854775808"
	return digits.length() < most.length() or (digits.length() == most.length() and digits <= most)

static func is_digits(text: String) -> bool:
	for k in text.length():
		if text[k] < "0" or text[k] > "9":
			return false
	return text != ""

func read_bool(data: Dictionary, key: String) -> bool:
	if data.get(key) is bool:
		return data[key]
	damaged(key)
	return false

func read_name(data: Dictionary, key: String) -> String:
	if is_name(data.get(key)):
		return data[key]
	damaged(key)
	return ""

# Test for a short text on one line
static func is_name(value: Variant) -> bool:
	if not value is String or value.length() > MAX_NAME:
		return false
	for k in value.length():
		if value.unicode_at(k) < 32:
			return false
	return true

func read_files(value: Variant) -> void:
	if not value is Dictionary:
		damaged("files")
		return
	for path in value:
		if not is_name(path) or not is_name(value[path]):
			damaged("files")
			return
	files = value

func read_buttons(value: Variant, total: int) -> void:
	if not value is String:
		damaged("buttons")
		return
	for part: String in value.split(" "):
		var held := part.get_slice("x", 0)
		var length := part.get_slice("x", 1)
		if part.get_slice_count("x") != 2 or not is_count(held, 0, BUTTONS) or not is_count(length, 1, total - frames):
			damaged("buttons")
			return
		buttons.append(held.to_int())
		lengths.append(length.to_int())
		frames += length.to_int()
	if frames != total:
		damaged("buttons")

# Test for a number written with digits only, between two others
static func is_count(text: String, least: int, most: int) -> bool:
	return text.length() <= 9 and is_digits(text) and text.to_int() >= least and text.to_int() <= most

func read_hashes(value: Variant) -> void:
	@warning_ignore("integer_division")
	if not value is Array or value.size() != frames / HASH_EVERY:
		damaged("hashes")
		return
	for h in value:
		if not (h is float or h is int) or h < 0 or h > MAX_HASH or h != floor(h):
			damaged("hashes")
			return
		hashes.append(int(h))

# Test for a script a replay may play: a file of ecl/, or a class of a pack
# (res://ecl/packs/petals#Flower), and no way out of there
static func is_allowed(path: String) -> bool:
	if not path.begins_with(ScriptFolder.BUILT_IN + "/") or path.contains("..") or path.simplify_path() != path:
		return false
	if not path.contains("#"):
		return ECLParser.is_script_file(path)
	var pack := path.get_slice("#", 0)
	return path.get_slice_count("#") == 2 and path.get_slice("#", 1).is_valid_ascii_identifier() \
			and pack.get_base_dir() == ScriptFolder.BUILT_IN_PACKS and pack.get_file().is_valid_filename()

static func script_exists(path: String) -> bool:
	if path.contains("#"):
		return FileAccess.file_exists(ScriptFolder.find(path.get_slice("#", 0) + "/pack.json"))
	return FileAccess.file_exists(ScriptFolder.find(path))

# ---------------------------------------------------------------------------
# The ones that were saved
# ---------------------------------------------------------------------------

# The files of FOLDER, the last one saved first
static func list_files() -> PackedStringArray:
	var found := []
	if DirAccess.dir_exists_absolute(FOLDER):
		for name in DirAccess.get_files_at(FOLDER):
			if name.get_extension() == EXTENSION:
				var path := FOLDER + "/" + name
				found.append([FileAccess.get_modified_time(path), path])
	found.sort()
	found.reverse()
	return PackedStringArray(found.map(func(f): return f[1]))
