extends RefCounted
class_name AssetList

# ---------------------------------------------------------------------------
# The sounds, music, enemy looks, bullets and background art a script can name. The
# built-in ones, then the ones listed in assets/assets.json, so adding some
# (or replacing a built-in one) needs no code:
#
#   {
#     "sounds": { "BELL": { "file": "sfx/bell.wav", "volume": -6 } },
#     "music":  { "BOSS_THEME": { "file": "music/boss.ogg", "loop_start": 12.5 } },
#     "looks":  { "PUPPET": { "image": "enemies/puppet.png", "scale": 0.5, "bobs": true },
#                 "GHOST": { "color": "#c080ff" } },   (animated ones: EnemyAnimation)
#     "bullets": { "LEAF": { "image": "bullets/leaf.png", "hitbox": 3, "tint": true } },
#     "portraits": { "PUPPET": { "NORMAL": "portraits/puppet.png", "ANGRY": "portraits/puppet_angry.png", "scale": 0.5 } },
#     "surfaces": { "MARBLE": "scenery/surfaces/marble.png" },
#     "images": {}, "props": {}, "backdrops": {}
#   }
#
# Then in a script: Sound.BELL, Music.BOSS_THEME, Look.PUPPET, Shape.LEAF, Surface.MARBLE,
# Portrait.PUPPET with Face.ANGRY, Image., Prop., Backdrop. (in ECL: the name alone, so it must be unique).
# Files are in assets/, or anywhere with a full path (res://...). A name that's
# already built in (GRAZE, FAIRY_BLUE...) replaces its file, but not a bullet's. A text alone is
# the file. A key that starts with _ is a note.
#
# A pack of ecl/packs/ can have its own assets.json, the same way, its files in
# the pack's folder. Its names can't clash with the others: BELL in the pack
# Petals is PETALS__BELL here (Sound.BELL in the pack's scripts,
# Petals.Sound.BELL in the ones that use it).
#
# Every name gets a number, in order: the game only stores numbers, so two
# players (or a replay) need the same list.
# ---------------------------------------------------------------------------

const PATH := "res://assets/assets.json"
const DIR := "res://assets/"
const PACKS_DIR := ScriptFolder.BUILT_IN_PACKS
# What scripts call each kind
const PREFIXES := { "Sound": "sounds", "Music": "music", "Look": "looks", "Shape": "bullets", "Portrait": "portraits",
		"Surface": "surfaces", "Image": "images", "Prop": "props", "Backdrop": "backdrops" }

# What each kind can say about one of its names: key -> default ("" = no file)
const KEYS := {
	"sounds": { "file": "", "volume": 0.0 },
	"music": { "file": "", "volume": 0.0, "loop": true, "loop_start": 0.0 },
	"looks": { "image": "", "scale": 0.5, "bobs": false, "color": "",
			"frame": [], "frame_time": 8.0, "idle": [], "move": [], "attack": [] },   # EnemyAnimation
	"bullets": { "image": "", "hitbox": 0.0, "tint": false },   # BulletCatalog
	"portraits": { "scale": 1.0, "color": "" },   # and an image per face
	"surfaces": { "file": "" }, "images": { "file": "" }, "props": { "file": "" }, "backdrops": { "file": "" },
}
# The key of a text alone
const MAIN_KEY := { "looks": "image", "bullets": "image", "portraits": "NORMAL" }
# The faces a portrait can have, besides the ones the JSON adds: any name in capitals
const FACES := { "NORMAL": 0, "HAPPY": 1, "ANGRY": 2, "SAD": 3, "SURPRISED": 4, "WORRIED": 5, "CONFIDENT": 6 }

# Names -> numbers, by kind. StgLibrary.NAMES points to these
static var sounds := {}
static var music := {}
static var looks := {}
static var bullets := {}
static var portraits := {}
static var faces := {}      # of every portrait
static var surfaces := {}
static var images := {}
static var props := {}
static var backdrops := {}
# What the JSON says, by kind: number -> its keys
static var entries := {}

# Reads the project's list
static func _static_init() -> void:
	load_text(FileAccess.get_file_as_string(PATH) if FileAccess.file_exists(PATH) else "{}", PATH)
	load_packs(ScriptFolder.packs())
	BulletCatalog.build()
	# Godot may have set up StgLibrary before this: give it the tables again
	if not StgLibrary.NAMES.is_empty():
		for prefix in PREFIXES:
			StgLibrary.NAMES[prefix][0] = table(PREFIXES[prefix])
		StgLibrary.NAMES["Face"][0] = faces

# Adds the lists of the packs, in the order of their folders' names
static func load_packs(dir := PACKS_DIR) -> void:
	var folders := Array(DirAccess.get_directories_at(dir))
	folders.sort()
	for folder: String in folders:
		var path := "%s/%s/assets.json" % [dir, folder]
		var info = JSON.parse_string(FileAccess.get_file_as_string("%s/%s/pack.json" % [dir, folder])) if FileAccess.file_exists("%s/%s/pack.json" % [dir, folder]) else null
		if FileAccess.file_exists(path) and info is Dictionary and str(info.get("name", "")) != "":
			add_text(FileAccess.get_file_as_string(path), path, pack_prefix(info.name))

# What goes before the names of a pack
static func pack_prefix(pack: String) -> String:
	return pack.to_upper() + "__"

# The table of a kind
static func table(kind: String) -> Dictionary:
	return { "sounds": sounds, "music": music, "looks": looks, "bullets": bullets, "portraits": portraits, "surfaces": surfaces,
			"images": images, "props": props, "backdrops": backdrops }[kind]

# Reads a list, over the built-in names. The tables are filled again in place,
# so everything that points to them sees the change. False if it has mistakes
static func load_text(text: String, path := "assets.json") -> bool:
	var built_in := {
		"sounds": ECLNames.Sounds, "music": {},
		"looks": { "INVISIBLE": -1, "FAIRY_BLUE": 0, "FAIRY_RED": 1, "FAIRY_BIG": 2 },
		"bullets": ECLNames.BulletTypes, "portraits": {},
		"surfaces": ECLNames.Surfaces, "images": ECLNames.Images,
		"props": ECLNames.Props, "backdrops": ECLNames.SpellBacks,
	}
	for kind in KEYS:
		table(kind).clear()
		table(kind).merge(built_in[kind])
		entries[kind] = {}
	faces.clear()
	faces.merge(FACES)
	var ok := add_text(text, path)
	BulletCatalog.build()
	return ok

# Adds a list to what's there. prefix: a pack's, whose files are next to its list
static func add_text(text: String, path: String, prefix := "") -> bool:
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("%s:%d: %s" % [path, json.get_error_line() + 1, json.get_error_message()])
		return false
	if not json.data is Dictionary:
		push_error("%s: it has to be { \"sounds\": { ... }, ... }" % path)
		return false
	var ok := true
	for kind: String in json.data:
		if kind.begins_with("_"):
			continue
		if not KEYS.has(kind) or not json.data[kind] is Dictionary:
			push_error("%s: unknown part \"%s\" (there are: %s)" % [path, kind, ", ".join(KEYS.keys())])
			ok = false
			continue
		for name: String in json.data[kind]:
			if not name.begins_with("_"):
				ok = add(kind, name, json.data[kind][name], path, prefix) and ok
	return ok

# Adds one name, or replaces its file. False if it has a mistake
static func add(kind: String, name: String, value: Variant, path: String, prefix := "") -> bool:
	var where := "%s: %s.%s: " % [path, kind, name]
	if not name.is_valid_ascii_identifier() or name != name.to_upper():
		push_error(where + "a name is in capitals, like BOSS_THEME")
		return false
	if value is String:
		value = { MAIN_KEY.get(kind, "file"): value }
	if not value is Dictionary:
		push_error(where + "expected a file, or { \"%s\": ... }" % MAIN_KEY.get(kind, "file"))
		return false
	var entry: Dictionary = KEYS[kind].duplicate()
	for key: String in value:
		if key.begins_with("_"):
			continue
		if kind == "portraits" and key == key.to_upper() and key.is_valid_ascii_identifier():   # a face
			if not value[key] is String or value[key] == "":
				push_error(where + "\"%s\" needs an image" % key)
				return false
			entry[key] = ""
			if not faces.has(key):
				faces[key] = faces.size()
		if not entry.has(key):
			push_error(where + "unknown key \"%s\" (there are: %s)" % [key, ", ".join(entry.keys())])
			return false
		if value[key] is int:
			value[key] = float(value[key])
		if typeof(value[key]) != typeof(entry[key]):
			push_error(where + "\"%s\" needs %s" % [key, { TYPE_STRING: "a text", TYPE_BOOL: "true or false", TYPE_ARRAY: "a list, like [0, 4]" }.get(typeof(entry[key]), "a number")])
			return false
		entry[key] = value[key]
	for key in ["file", "image"] + (entry.keys().filter(func(k): return faces.has(k)) if kind == "portraits" else []):
		if entry.get(key, "") != "":
			if not entry[key].begins_with("res://"):
				entry[key] = (DIR if prefix == "" else path.get_base_dir() + "/") + entry[key]
			if not ResourceLoader.exists(entry[key]):
				push_error(where + "there's no file %s (or Godot hasn't imported it yet)" % entry[key])
				return false
	if entry.has("file") and entry.file == "":
		push_error(where + "it needs its \"file\"")
		return false
	if kind == "portraits":
		if not entry.has("NORMAL") and entry.color == "":
			push_error(where + "it needs at least a \"NORMAL\" image (or a \"color\", for a plain shape)")
			return false
		if entry.color != "" and not Color.html_is_valid(entry.color):
			push_error(where + "\"color\" is like \"#ff8040\"")
			return false
	if kind == "bullets":
		if entry.image == "":
			push_error(where + "it needs its \"image\"")
			return false
		if bullets.has(prefix + name):
			push_error(where + "there's already a shape with this name")
			return false
		var mistake := BulletCatalog.check_own(load(entry.image), entry.hitbox, entry.tint)
		if mistake != "":
			push_error(where + mistake)
			return false
	if kind == "looks":
		if entry.image == "" and entry.color == "":
			push_error(where + "it needs an \"image\" or a \"color\"")
			return false
		if entry.color != "" and not Color.html_is_valid(entry.color):
			push_error(where + "\"color\" is like \"#ff8040\"")
			return false
	if kind == "looks":
		var mistake := check_pictures(entry)
		if mistake != "":
			push_error(where + mistake)
			return false
	name = prefix + name
	var names := table(kind)
	if not names.has(name):
		names[name] = names.values().max() + 1 if not names.is_empty() else 0
	entries[kind][names[name]] = entry
	return true

# What's wrong with the animations of a look (EnemyAnimation), "" if nothing
@warning_ignore("integer_division")
static func check_pictures(look: Dictionary) -> String:
	for key: String in ["frame", "idle", "move", "attack"]:
		var pair: Array = look[key]
		if pair.is_empty():
			continue
		if pair.size() != 2 or not pair.all(func(n): return (n is float or n is int) and n == floorf(n) and n >= 0) or pair[1] < 1:
			return "\"%s\" is two whole numbers, like %s" % [key, "[64, 64]" if key == "frame" else "[0, 4]: the first picture, and how many"]
	if look.frame.is_empty():
		return "" if look.idle.is_empty() and look.move.is_empty() and look.attack.is_empty() else "its pictures need a \"frame\": the size of one"
	if look.image == "" or look.idle.is_empty():
		return "a \"frame\" needs an \"image\" and an \"idle\""
	if look.frame_time < 1 or look.frame_time != floorf(look.frame_time):
		return "\"frame_time\" is a whole number of frames, at least 1"
	var size: Vector2 = load(look.image).get_size()
	if look.frame[0] < 1 or look.frame[0] > size.x or look.frame[1] > size.y:
		return "a \"frame\" of %dx%d doesn't fit in its image (%dx%d)" % [look.frame[0], look.frame[1], size.x, size.y]
	var count := (int(size.x) / int(look.frame[0])) * (int(size.y) / int(look.frame[1]))
	for key: String in ["idle", "move", "attack"]:
		if not look[key].is_empty() and look[key][0] + look[key][1] > count:
			return "\"%s\" goes to picture %d, its image has %d of them (0 to %d)" % [key, look[key][0] + look[key][1] - 1, count, count - 1]
	return ""

# What the JSON says about a number, {} if it doesn't
static func entry_of(kind: String, number: int) -> Dictionary:
	return entries[kind].get(number, {})

# The image of a portrait's face, its normal one if it has no such face, ""
# if it has none at all (then it's a plain shape of its "color")
static func face_image(number: int, face: int) -> String:
	var entry := entry_of("portraits", number)
	return entry.get(faces.find_key(face), entry.get("NORMAL", ""))

# The number of a name, whatever its kind (ECL scripts), -1 if there's none
static func find_number(name: String) -> int:
	for kind in KEYS:
		var names := table(kind)
		if names.has(name):
			return names[name]
	return -1
