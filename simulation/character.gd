extends RefCounted
class_name Character

# ---------------------------------------------------------------------------
# A playable character: its name and stats, read from its JSON file in
# res://character/ (one file per character, e.g. character/reimu.json).
# The file's "shot_types" list holds the character's shot types: the path of
# an .ir5f script (its ShotType class says how it fires and which Bomb it
# has), or { "script": path } with any section that differs from the rest of
# the file ("movement"...). One Character = the character with one of them.
#
#   var reimu_b := Character.load_id("reimu", 1)   # shot type 1 (from 0)
#   var game := GameState.new(seed, PlayerState.new(reimu_b))
#
# Distances in the file are in px (decimals allowed), times in frames.
# They're turned into game units (256 = 1 px) once, here, so the simulation
# stays integer-only. Any key left out keeps the default below (Reimu's);
# an unknown key is reported (likely a typo).
#
# Not game state: same file = same character. A replay stores which
# character and shot type were played, next to the seed.
#
# The rules shared by every character (max lives / bombs / power, respawn,
# extends) stay in PlayerState.
# ---------------------------------------------------------------------------

const FOLDER := "res://character"
const DEFAULT_ID := "reimu"

# --- Who ---
var id := DEFAULT_ID          # the file's name without .json
var name := "Reimu Hakurei"   # shown in menus and the HUD
var title := ""               # optional subtitle ("Shrine Maiden of Paradise")
var shot_type := ""           # the name of the shot type picked ("" if the file has none)
var shot_index := 0           # which one, from 0
var shot_types := PackedStringArray()   # the names of all the file's shot types
var error := ""               # why its file can't be used at all, "" = it can

# --- Movement and hitbox (units) ---
var normal_speed := px(4.25)      # per frame
var focused_speed := px(2.0)      # per frame, focus held
var hitbox_radius := px(2.3)      # the player's hitbox
var graze_radius := px(16.0)      # bullets this close (plus their own radius) graze

# --- Lives and bombs ---
var start_lives := 2              # spare lives at the start (the one being played not counted)
var start_bombs := 3              # bombs at the start, and again after each death
var deathbomb_frames := 8         # after a hit: a bomb in this window saves you
# From the Bomb class of the shot type
var bomb_frames := 150            # how long a bomb lasts (its script runs meanwhile)
var bomb_invincible := 210        # invincibility from a bomb (outlasts it a little)
var bomb_speed := 256             # the player's speed during it, 256 = as usual
var bomb_script: PlayerScript     # what the bomb does
# Used when there's no bomb script, or it has mistakes: clears everything and
# hurts every enemy (bosses less), every frame
const DEFAULT_BOMB_SCRIPT := """
SFX SPELL_CARD
REP
	CLR
	DMG 4 1
	PAU 1
END
"""

# --- Shots ---
var script_path := ""                    # the shot type's .ir5f file ("" = DEFAULT_SCRIPT)
var shot_script: PlayerScript            # how it fires, compiled when the file is read
# Used when there's no script, or it has mistakes: straight shots, sprite 0
const DEFAULT_SCRIPT := """
SHT 0 px(-6) px(-16) UP px(20) 2
SHT 0 px(6) px(-16) UP px(20) 2
$0 = 0
REP $OPTIONS
	SHO $0 0 0 0 UP px(20) 2
	$0 += 1
END
PAU 4
"""

# --- Options ---
# Spots around the player (units), by option count, unfocused then focused:
# option_offsets[count - 1][0 or 1][k]
var option_offsets := [
	[[Vector2i(0, -28)], [Vector2i(0, -24)]],
	[[Vector2i(-24, -8), Vector2i(24, -8)], [Vector2i(-10, -24), Vector2i(10, -24)]],
	[[Vector2i(-24, -8), Vector2i(0, -28), Vector2i(24, -8)], [Vector2i(-14, -20), Vector2i(0, -28), Vector2i(14, -20)]],
	[[Vector2i(-32, 0), Vector2i(-14, -24), Vector2i(14, -24), Vector2i(32, 0)],
			[Vector2i(-18, -18), Vector2i(-7, -28), Vector2i(7, -28), Vector2i(18, -18)]],
]
var option_ease := 4              # each frame an option covers 1/option_ease of the way left

# --- Art (drawing only: never changes the game) ---
var shot_sheet := "res://assets/player/reimu/shot.png"     # shots and options; sprites point up
var body_sheet := "res://assets/player/reimu/player.png"   # body frames in a row, centered on the hitbox
var body_frame := Vector2(32, 48)                          # px, one frame
var body_frames := 4                                       # frames in the loop
var body_frame_time := 8                                   # game frames per animation frame
var portrait := ""                                         # in a dialogue: a name of "portraits" in assets/assets.json
var option_region := Rect2(0, 0, 16, 16)                   # on shot_sheet
# The shot sprites on shot_sheet, numbered from 0 for the scripts (SHT 0 ...),
# with their default hitbox (units) and optional names
var sprites: Array[Rect2] = [Rect2(21, 1, 6, 14), Rect2(20, 17, 8, 14)]
var sprite_radius := PackedInt32Array([px(4.0), px(6.0)])
var sprite_sheets: Array[String] = ["", ""]   # drawing only: another image than shot_sheet ("" = shot_sheet)
var sprite_spin := PackedFloat32Array([0.0, 0.0])   # drawing only: degrees a frame, 0 = points where it flies
var sprite_names := {}   # name -> number, for the scripts

# Builds the default character (Reimu, the values above)
func _init() -> void:
	shot_script = PlayerScript.compile("(default shot script)", DEFAULT_SCRIPT, {}, PlayerScript.Kind.SHOT)
	bomb_script = PlayerScript.compile("(default bomb script)", DEFAULT_BOMB_SCRIPT, {}, PlayerScript.Kind.BOMB)
	for count in option_offsets.size():
		for focus in 2:
			var spots: Array = option_offsets[count][focus]
			for k in spots.size():
				spots[k] = spots[k] * GameBoard.UNIT

# px (may have decimals) -> units
static func px(value: float) -> int:
	return roundi(value * GameBoard.UNIT)

# The path of a character's file from its id
static func path_of(p_id: String) -> String:
	return FOLDER.path_join(p_id + ".json")

# Loads a character by id ("reimu") with shot type p_shot; the default
# character if it can't
static func load_id(p_id: String, p_shot := 0) -> Character:
	return load_file(path_of(p_id), p_shot)

# Loads a character file with shot type p_shot; anything missing or wrong
# keeps the default value (each problem is reported with push_error)
static func load_file(path: String, p_shot := 0) -> Character:
	var c := Character.new()
	c.id = path.get_file().get_basename()
	if not FileAccess.file_exists(path):
		c.error = "no file %s" % path
		push_error("Character: %s, using the default character" % c.error)
		return c
	var json := JSON.new()
	var text := FileAccess.get_file_as_string(path)
	ECLScripts.note_file(path, text)
	if json.parse(text) != OK:
		c.error = "%s line %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()]
		push_error("Character: %s, using the default character" % c.error)
		return c
	if typeof(json.data) != TYPE_DICTIONARY:
		c.error = "%s must hold one { } object" % path
		push_error("Character: %s, using the default character" % c.error)
		return c
	c.read(json.data, path, p_shot)
	return c

# Every (character id, shot type) pair in FOLDER, for a select screen
static func list_choices() -> Array:
	var choices := []
	for p_id in list_ids():
		var count := 1
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path_of(p_id))) == OK and typeof(json.data) == TYPE_DICTIONARY \
				and typeof(json.data.get("shot_types")) == TYPE_ARRAY:
			count = maxi(json.data["shot_types"].size(), 1)
		for k in count:
			choices.append([p_id, k])
	return choices

# All the characters in FOLDER, sorted by id (for a select screen)
static func list_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".json"):
			ids.append(file.get_basename())
	ids.sort()
	return ids

# ---------------------------------------------------------------------------
# Reading the file
# ---------------------------------------------------------------------------

# Sections and keys the file may hold
const KEYS := {
	"": ["name", "title", "shot_types", "movement", "lives", "options", "art"],
	"shot_type": ["script", "movement", "lives", "options", "art"],
	"movement": ["speed", "focused_speed", "hitbox_radius", "graze_radius"],
	"lives": ["start_lives", "start_bombs", "deathbomb_frames"],
	"options": ["ease", "unfocused", "focused"],
	"art": ["shot_sheet", "body_sheet", "body_frame", "body_frames", "body_frame_time", "portrait", "option_region", "sprites"],
}

var _path := ""    # the file being read, for error messages
var _where := ""   # the section being read ("movement."), for error messages
var _scope := ""   # the shot type being read ("shot_types[1]."), for error messages

# Fills the values from the file's data, with shot type p_shot
func read(data: Dictionary, path: String, p_shot := 0) -> void:
	_path = path
	_scope = ""
	_where = ""
	check_keys(data, "")
	name = text(data, "name", name)
	title = text(data, "title", title)
	read_sections(data)
	_where = ""
	read_shot_type(data, p_shot)
	_scope = ""
	_where = ""

# The shot type p_shot of the file's "shot_types" list: its sections go over
# the file's
func read_shot_type(data: Dictionary, p_shot: int) -> void:
	if not data.has("shot_types"):
		return
	var list: Variant = data["shot_types"]
	if typeof(list) != TYPE_ARRAY or list.is_empty() or list.any(func(t): return typeof(t) != TYPE_STRING and typeof(t) != TYPE_DICTIONARY):
		report("shot_types", "should be a list of .ir5f files, one per shot type")
		return
	shot_index = p_shot
	if p_shot < 0 or p_shot >= list.size():
		report("shot_types", "has no shot type %d (0 to %d), using 0" % [p_shot, list.size() - 1])
		shot_index = 0
	var picked: Dictionary = list[shot_index] if typeof(list[shot_index]) == TYPE_DICTIONARY else { "script": list[shot_index] }
	_scope = "shot_types[%d]." % shot_index
	_where = ""
	check_keys(picked, "shot_type")
	script_path = text(picked, "script", "")
	read_sections(picked)
	# The names of all of them, for a select screen
	for k in list.size():
		var file: String = list[k] if typeof(list[k]) == TYPE_STRING else str(list[k].get("script", ""))
		var compiled := compile_script(file, k != shot_index)
		shot_types.append(compiled.get("name", "Shot %d" % (k + 1)))
		if k == shot_index and not compiled.is_empty():
			use_script(compiled)
	shot_type = shot_types[shot_index]

# Compiles a shot type's .ir5f file (path relative to the JSON's folder): see
# StgCompiler.compile_player; {} if it can't. quiet: only its name matters
func compile_script(file: String, quiet: bool) -> Dictionary:
	var full := file if file.begins_with("res://") else _path.get_base_dir().path_join(file)
	if file == "" or not FileAccess.file_exists(full):
		if not quiet:
			report("shot_types", "has no file '%s'" % full)
		return {}
	var compiler := StgCompiler.new()
	compiler.quiet = quiet
	var compiled := compiler.compile_player(full, FileAccess.get_file_as_string(full), [] if quiet else sprite_names.keys())
	if compiled.is_empty() and not quiet:
		push_error("Character %s: the shot type %s can't be used (see above), using the default one" % [_path, full])
	return compiled

# Takes the shot and the bomb of a compiled shot type (the default ones stay
# if something is wrong)
func use_script(compiled: Dictionary) -> void:
	var shot := PlayerScript.compile(script_path, compiled.shot, sprite_names, PlayerScript.Kind.SHOT, compiled.shot_lines)
	if shot != null:
		shot_script = shot
	if compiled.bomb == "":
		return
	var bomb := PlayerScript.compile(script_path, compiled.bomb, sprite_names, PlayerScript.Kind.BOMB, compiled.bomb_lines)
	if bomb != null:
		bomb_script = bomb
		bomb_frames = clampi(compiled.duration, 1, 3600)
		bomb_invincible = clampi(compiled.invincibility, 0, 3600)
		bomb_speed = clampi(compiled.player_speed, 0, 1024)

# Reads the stat sections present in data (the file, or a shot type)
func read_sections(data: Dictionary) -> void:
	var m := section(data, "movement")
	normal_speed = distance(m, "speed", normal_speed, 1)
	focused_speed = distance(m, "focused_speed", focused_speed, 1)
	hitbox_radius = distance(m, "hitbox_radius", hitbox_radius, 1)
	graze_radius = distance(m, "graze_radius", graze_radius, 0)

	var l := section(data, "lives")
	start_lives = number(l, "start_lives", start_lives, 0, PlayerState.MAX_LIVES)
	start_bombs = number(l, "start_bombs", start_bombs, 0, PlayerState.MAX_BOMBS)
	deathbomb_frames = number(l, "deathbomb_frames", deathbomb_frames, 1, 600)

	var o := section(data, "options")
	option_ease = number(o, "ease", option_ease, 1, 64)
	for focus in 2:
		var key: String = ["unfocused", "focused"][focus]
		if o.has(key):
			read_spots(o[key], focus, key)

	var a := section(data, "art")
	shot_sheet = text(a, "shot_sheet", shot_sheet)
	body_sheet = text(a, "body_sheet", body_sheet)
	body_frame = vector(a, "body_frame", body_frame)
	body_frames = number(a, "body_frames", body_frames, 1, 256)
	body_frame_time = number(a, "body_frame_time", body_frame_time, 1, 600)
	portrait = text(a, "portrait", portrait)
	if portrait != "" and not AssetList.portraits.has(portrait):
		report("portrait", "isn't one of the \"portraits\" of assets/assets.json")
		portrait = ""
	option_region = region(a, "option_region", option_region)
	if a.has("sprites"):
		read_sprites(a["sprites"])

# Option spots: a list per option count (1 to MAX_OPTIONS), each a list of
# that many [x, y] in px
func read_spots(value: Variant, focus: int, where: String) -> void:
	if typeof(value) != TYPE_ARRAY or value.size() != PlayerState.MAX_OPTIONS:
		report(where, "should be %d lists of spots (for 1 to %d options)" % [PlayerState.MAX_OPTIONS, PlayerState.MAX_OPTIONS])
		return
	var all := []
	for count in PlayerState.MAX_OPTIONS:
		var spots: Variant = value[count]
		if typeof(spots) != TYPE_ARRAY or spots.size() != count + 1:
			report(where, "list %d should hold %d spots [x, y]" % [count + 1, count + 1])
			return
		var units := []
		for spot: Variant in spots:
			if not is_pair(spot):
				report(where, "a spot should be [x, y] in px")
				return
			units.append(Vector2i(px(spot[0]), px(spot[1])))
		all.append(units)
	for count in PlayerState.MAX_OPTIONS:
		option_offsets[count][focus] = all[count]

# The shot sprites: a list of [x, y, width, height] on the shot sheet, or
# { "region": [x, y, w, h], "radius": px, "name": "NEEDLE" } (radius: the
# default hitbox, half the smaller side if left out; name: usable in scripts;
# "sheet": another image; "spin": degrees it turns a frame)
func read_sprites(value: Variant) -> void:
	_where = "art."
	if typeof(value) != TYPE_ARRAY or value.is_empty():
		report("sprites", "should be a list of sprites, at least one")
		return
	var new_sprites: Array[Rect2] = []
	var radii := PackedInt32Array()
	var sheets: Array[String] = []
	var spins := PackedFloat32Array()
	var names := {}
	for k in value.size():
		var entry: Variant = value[k]
		var data: Dictionary = entry if typeof(entry) == TYPE_DICTIONARY else { "region": entry }
		for key in data:
			if not key in ["region", "radius", "name", "sheet", "spin"]:
				push_error("Character %s: \"%sart.sprites[%d].%s\" unknown key, ignored (expected one of: region, radius, name, sheet, spin)" % [_path, _scope, k, key])
		var rect := region(data, "region", Rect2())
		if rect.size.x <= 0 or rect.size.y <= 0:
			report("sprites", "sprite %d needs a region [x, y, width, height]" % k)
			return
		new_sprites.append(rect)
		var sheet := text(data, "sheet", "")
		if sheet != "" and not ResourceLoader.exists(sheet):
			report("sprites", "sprite %d: no image %s" % [k, sheet])
			sheet = ""
		sheets.append(sheet)
		var spin: Variant = data.get("spin", 0.0)
		if typeof(spin) != TYPE_FLOAT and typeof(spin) != TYPE_INT:
			report("sprites", "sprite %d: spin should be a number of degrees a frame" % k)
			spin = 0.0
		spins.append(spin)
		radii.append(distance(data, "radius", px(minf(rect.size.x, rect.size.y) / 2.0), 0))
		if data.has("name"):
			var sprite_name := str(data["name"])
			if not sprite_name.is_valid_identifier() or names.has(sprite_name):
				report("sprites", "sprite %d: the name '%s' isn't a usable name, or is taken" % [k, sprite_name])
			else:
				names[sprite_name] = k
	sprites = new_sprites
	sprite_radius = radii
	sprite_sheets = sheets
	sprite_spin = spins
	sprite_names = names

# --- Value readers: each returns the default (and reports why) when the value is wrong ---

# A sub-object of the file ({} when missing); checks its keys
func section(data: Dictionary, key: String, prefix := "") -> Dictionary:
	_where = prefix
	if not data.has(key):
		return {}
	if typeof(data[key]) != TYPE_DICTIONARY:
		report(prefix + key, "should be an object { }")
		return {}
	check_keys(data[key], prefix + key)
	_where = prefix + key + "."
	return data[key]

# Reports keys the file isn't expected to have (typos)
func check_keys(data: Dictionary, where: String) -> void:
	for key in data:
		if not key in KEYS[where]:
			var key_path := str(key) if where == "" or where == "shot_type" else where + "." + str(key)
			push_error("Character %s: \"%s\" unknown key, ignored (expected one of: %s)" % [_path, _scope + key_path, ", ".join(KEYS[where])])

# A whole number between low and high
func number(data: Dictionary, key: String, default: int, low: int, high: int) -> int:
	if not data.has(key):
		return default
	var v: Variant = data[key]
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT or v != floorf(v):
		report(key, "should be a whole number")
		return default
	if v < low or v > high:
		report(key, "should be between %d and %d" % [low, high])
		return default
	return int(v)

# A distance in px (decimals allowed), at least low units, turned into units
func distance(data: Dictionary, key: String, default: int, low: int) -> int:
	if not data.has(key):
		return default
	var v: Variant = data[key]
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		report(key, "should be a number of px")
		return default
	var units := px(v)
	if units < low or units > 1024 * GameBoard.UNIT:
		report(key, "is out of range")
		return default
	return units

# Some text
func text(data: Dictionary, key: String, default: String) -> String:
	if not data.has(key):
		return default
	if typeof(data[key]) != TYPE_STRING:
		report(key, "should be text in quotes")
		return default
	return data[key]

# [x, y]
func vector(data: Dictionary, key: String, default: Vector2) -> Vector2:
	if not data.has(key):
		return default
	if not is_pair(data[key]):
		report(key, "should be [x, y]")
		return default
	return Vector2(data[key][0], data[key][1])

# [x, y, width, height] on a sheet, in px
func region(data: Dictionary, key: String, default: Rect2) -> Rect2:
	if not data.has(key):
		return default
	var v: Variant = data[key]
	if typeof(v) != TYPE_ARRAY or v.size() != 4 or v.any(func(n): return typeof(n) != TYPE_FLOAT and typeof(n) != TYPE_INT):
		report(key, "should be [x, y, width, height]")
		return default
	return Rect2(v[0], v[1], v[2], v[3])

# True for [number, number]
static func is_pair(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and v.size() == 2 \
			and (typeof(v[0]) == TYPE_FLOAT or typeof(v[0]) == TYPE_INT) \
			and (typeof(v[1]) == TYPE_FLOAT or typeof(v[1]) == TYPE_INT)

# Reports a problem in the file (the default value is kept)
func report(key: String, problem: String) -> void:
	push_error("Character %s: \"%s\" %s (default kept)" % [_path, _scope + _where + key, problem])
