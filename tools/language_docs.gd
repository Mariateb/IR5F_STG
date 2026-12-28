extends RefCounted
# Reads the documentation of the .ir5f language, the Markdown files of
# tools/docs/. Everything shown about the language comes from there: the
# hover of the editors (tools/write_syntax.gd) and the reference page
# (tools/write_stg_reference.gd).
#
# An entry:
#   ## fire_ring                    its name
#   `fire_ring(...)`                how it's written (only for what isn't in StgLibrary)
#   Paragraphs, with `code` and **bold**.
#   - amount: a parameter
#   ```                             an example (the stg test compiles them all;
#   ...                             ```text: not this one)
#   ```
#   > a note
#   See: fire_fan, step.turn        names of other entries
# It belongs to the "# section" above it: the keys of SECTIONS. Something in
# StgLibrary with no entry, or with a parameter missing, is an error (check).

const DIR := "res://tools/docs"

# section -> { before: what goes before the name in an editor's key, shown:
# before the name in the signature, in: where it's true, for: the place of a
# script it's about (find_place in addons/ir5f/hover.gd), see: its prefix in "See:" }
const SECTIONS := {
	"language": {}, "engine_methods": {}, "classes": {},
	"movement": {}, "flow": {}, "spawning": {}, "enemies": {}, "dialogue": { "shown": "This.boss." }, "attacks": {}, "bullets": {}, "screen": {}, "player_effects": {}, "background": {}, "level": {}, "finding": {}, "drawing": { "in": "In on_draw" }, "math": {},
	"shots": { "before": ".", "shown": "Rice.", "in": "On a bullet class" },
	"groups": { "before": ".", "shown": "Rice.all.", "in": "On every bullet of a class, or of a Group", "see": "group." },
	"steps": { "in": "In a bullet's main", "for": "steps", "see": "step." },
	"event_orders": { "before": ".", "shown": "This.", "in": "In a bullet's on_touch and on_bounce, on this or on the other bullet", "for": "event", "see": "do." },
	"playershots": { "before": ".", "shown": "Needle.", "in": "On a PlayerShot class", "for": "player", "see": "shot." },
	"bombs": { "in": "In a bomb", "for": "player", "see": "bomb." },
	"order": { "before": ".", "shown": "left.", "in": "On an enemy kept in a variable", "see": "order." },
	"enemy_values": { "before": ".", "in": "On an enemy kept in a variable", "see": "enemy." },
	"task": { "before": ".", "in": "On a Task", "see": "task." },
	"laser": { "before": ".", "shown": "beam.", "in": "On a laser kept in a variable", "for": "laser", "see": "laser." },
	"laser_values": { "before": ".", "in": "On a laser kept in a variable", "for": "laser", "see": "laser." },
	"plane": { "before": ".", "shown": "water.", "in": "On a plane of the background kept in a variable", "for": "plane", "see": "plane." },
	"decoration": { "before": ".", "shown": "lantern.", "in": "On an object of the background kept in a variable", "for": "decoration", "see": "decoration." },
	"stageeffect": { "before": ".", "shown": "mist.", "in": "On an effect of the background kept in a variable", "for": "stageeffect", "see": "stageeffect." },
	"list": { "before": ".", "shown": "spots.", "in": "On a list that can change", "for": "list", "see": "list." },
	"values": {}, "constants": {},
	"event_values": { "in": "In a bullet's on_burst, on_bounce, on_death and on_touch", "for": "event", "see": "event." },
	"settings": { "before": "=", "see": "setting." },
}

# What StgCompiler handles itself: [signature, result]
const SPECIAL := {
	"wait_until": ["bool condition", ""],
	"wait_for_move": ["", ""],
	"run": ["Pattern pattern", ""],
	"start": ["method what", "Task"],
	"stop_other_tasks": ["", ""],
	"print": ["any values", ""],
	"end_attack": ["", ""],
	"spawn": ["class who, Point at=", "Enemy"],
	"summon": ["class who, Point at", "Enemy"],
	"offset": ["Angle angle, Length distance", "Point"],
	"angle_to": ["Point target", "Angle"],
	"distance_to": ["Point target", "Length"],
	"random_from": ["T[] list", "T"],
	"spawn_row": [StgLibrary.ROW, ""],
	"spawn_ring": [StgLibrary.RING, ""],
	"summon_row": [StgLibrary.ROW, ""],
	"summon_ring": [StgLibrary.RING, ""],
	"send": ["text message", ""],
	"wait_for_message": ["text message", ""],
	"wait_for_beat": ["int beats=1", ""],
	"section": ["text name", ""],
	"show_title": ["Frames time=180", ""],
	"restart_from": ["text section=", ""],
	"go_to": ["class stage", ""],
	"keep_value": ["text name, int value", ""],
	"get_kept_value": ["text name, int start=0", "int"],
	"load_map": ["class map, Point start=", ""],
	"level_point": ["Point at", "Point"],
	"find_nearest": ["class who, Point to=", "Enemy"],
	"find_all": ["class who", "one after the other"],
	"count_enemies": ["class who", "int"],
	"count_bullets": ["Point at, Length radius", "int"],
	"Background.get_side": StgLibrary.GET_SIDE,
}
const ASK := ["text question, text answers...", "int"]
const TASK := { "stop": [""], "is_running": ["bool"] }
const ORDER := { "start": ["method what"] }
const EXTRA_VALUES := { "Player.options": ["Option[]"] }
const EXTRA_CLASSES := ["Bezier", "Field", "Screen", "Panel", "Background", "Option", "Sprite", "Player", "Group", "Task", "Laser", "Plane", "Decoration", "StageEffect", "Rules", StgLibrary.TEAM_CARD]

static var problems := []

# Reads every file: { section: { name: { sig, intro, params, more, notes, see } } }
# intro and more are blocks, [kind, text] with kind "text" or "code": what comes
# before the first example, and the rest. params: [[how it's written, text]]
static func read() -> Dictionary:
	problems = []
	var docs := {}
	for section in SECTIONS:
		docs[section] = {}
	for file in DirAccess.get_files_at(DIR):
		if file.get_extension() == "md":
			read_file(file, docs)
	return docs

static func read_file(file: String, docs: Dictionary) -> void:
	var section := ""
	var entry := {}
	var code := []
	var kind := ""   # of the example being read, "" outside one
	var number := 0
	for line in FileAccess.get_file_as_string(DIR + "/" + file).split("\n"):
		number += 1
		if kind != "":
			if line == "```":
				entry.more.append([kind, "\n".join(code)])
				kind = ""
			else:
				code.append(line)
		elif line.begins_with("```"):
			code = []
			kind = "text_code" if line == "```text" else "code"
		elif line.begins_with("## "):
			var name := line.substr(3).strip_edges()
			entry = { "sig": "", "intro": [], "params": [], "more": [], "notes": [], "see": [], "line": "%s:%d" % [file, number] }
			if docs[section].has(name):
				problems.append("%s:%d: %s is there twice" % [file, number, name])
			docs[section][name] = entry
		elif line.begins_with("# "):
			section = line.substr(2).strip_edges()
			if not SECTIONS.has(section):
				problems.append("%s:%d: there's no section %s" % [file, number, section])
				docs[section] = {}
		elif line.strip_edges() == "" or entry.is_empty():
			continue
		elif line.begins_with("- "):
			var text := line.substr(line.find(":") + 1).strip_edges()
			entry.params.append([line.substr(2).get_slice(":", 0), text.left(1).to_upper() + text.substr(1)])
		elif line.begins_with("> "):
			entry.notes.append(line.substr(2))
		elif line.begins_with("See: "):
			entry.see = Array(line.substr(5).split(", "))
		elif line.begins_with("`") and line.ends_with("`") and entry.intro.is_empty() and entry.sig == "" and line.count("`") == 2:
			entry.sig = line.trim_prefix("`").trim_suffix("`")
		else:
			(entry.intro if entry.more.is_empty() else entry.more).append(["text", line])

# The documentation, completed with what StgLibrary knows: signatures, types
# and default values of the parameters, names of the constants
static func build() -> Dictionary:
	var docs := read()
	for section in docs:
		for name in docs[section]:
			complete(section, name, docs[section][name])
	check(docs)
	return docs

static func complete(section: String, name: String, entry: Dictionary) -> void:
	var shown: String = SECTIONS.get(section, {}).get("shown", "") + name
	match section:
		"movement", "flow", "spawning", "enemies", "dialogue", "attacks", "bullets", "screen", "player_effects", "background", "level", "finding", "drawing", "math", "event_orders", "shots", "groups", "steps", "playershots", "bombs", "order", "laser", "plane", "decoration", "stageeffect", "list":
			var rule := find_function(section, name)
			if rule.is_empty():
				problems.append("%s: %s doesn't exist" % [entry.line, name])
				return
			var given := {}
			for p in entry.params:
				given[p[0]] = p[1]
			var written := PackedStringArray()
			entry.params = []
			for p in StgLibrary.signature(rule[0]):
				var text := "%s %s%s" % [type_text(p.type), p.name, default_text(p.type, p.default)]
				written.append(text if p.default != "" or not rule[0].contains(p.name + "=") else "[%s]" % text)
				if not given.has(p.name):
					problems.append("%s: %s: the parameter %s has no description" % [entry.line, name, p.name])
				entry.params.append([text, given.get(p.name, "")])
				given.erase(p.name)
			for p in given:
				problems.append("%s: %s has no parameter %s" % [entry.line, name, p])
			entry.sig = "%s(%s)%s" % [shown, ", ".join(written), "" if rule[1] == "" else " -> " + ("the same type" if rule[1] == "T" else rule[1])]
		"values", "event_values", "enemy_values", "task", "laser_values":
			var type := find_value(section, name)
			if type == "":
				problems.append("%s: %s doesn't exist" % [entry.line, name])
			entry.sig = "stop()" if name == "stop" else "%s %s" % [type, name]
		"settings":
			var p := find_setting(name)
			if p.is_empty():
				problems.append("%s: there's no setting %s" % [entry.line, name])
				return
			entry.sig = "%s %s%s" % [type_text(p.type), p.name, default_text(p.type, p.default)]
		"constants":
			if not StgLibrary.NAMES.has(name):
				problems.append("%s: %s doesn't exist" % [entry.line, name])
				return
			entry.sig = name + ".NAME"
			entry.names = StgCompiler.names_of(name)
		_:
			if entry.sig == "":
				problems.append("%s: %s needs a line that says how it's written, like `%s`" % [entry.line, name, name])

# [its signature, its result ("" for none)], [] if there's none
static func find_function(section: String, name: String) -> Array:
	match section:
		"shots": return [StgLibrary.SHOTS[name][0], ""] if StgLibrary.SHOTS.has(name) else []
		"steps": return [StgLibrary.STEPS[name][0], ""] if StgLibrary.STEPS.has(name) else []
		"groups": return [StgLibrary.GROUP_METHODS[name][0], "int" if name == "clear" else ""] if StgLibrary.GROUP_METHODS.has(name) else []
		"bombs": return [StgLibrary.BOMB_FUNCTIONS[name][0], ""] if StgLibrary.BOMB_FUNCTIONS.has(name) else []
		"playershots": return [StgLibrary.PLAYER_FIRE + ", place at=", ""] if name == "fire" else []
		"event_orders": return [StgLibrary.EVENT_METHODS[name][0], ""] if StgLibrary.EVENT_METHODS.has(name) else []
		"dialogue" when name == "ask": return ASK
		"dialogue": return [StgLibrary.TALK[name][0], ""] if StgLibrary.TALK.has(name) else []
		"laser": return [StgLibrary.LASER_METHODS[name][0], ""] if StgLibrary.LASER_METHODS.has(name) else []
		"stageeffect": return [StgLibrary.STAGE_EFFECT_METHODS[name][0], ""] if StgLibrary.STAGE_EFFECT_METHODS.has(name) else []
		"decoration": return [StgLibrary.DECORATION_METHODS[name][0], ""] if StgLibrary.DECORATION_METHODS.has(name) else []
		"plane": return [StgLibrary.PLANE_METHODS[name][0], ""] if StgLibrary.PLANE_METHODS.has(name) else []
		"list": return [StgLibrary.LIST_METHODS[name][0], ""] if StgLibrary.LIST_METHODS.has(name) else []
		"order": return [ORDER[name][0], ""] if ORDER.has(name) else []
	if SPECIAL.has(name):
		return SPECIAL[name]
	if section == "math":
		return [StgLibrary.MATH[name][0], StgLibrary.MATH[name][1]] if StgLibrary.MATH.has(name) else []
	return [StgLibrary.FUNCTIONS[name][0], "int" if name == "clear_bullets" else StgLibrary.SCENERY_MAKERS[name][0] if StgLibrary.SCENERY_MAKERS.has(name) else ""] if StgLibrary.FUNCTIONS.has(name) else []

# The type of a value, "" if there's none
static func find_value(section: String, name: String) -> String:
	var tables: Array = { "event_values": [StgLibrary.BULLET_VALUES], "enemy_values": [StgLibrary.ENEMY_VALUES], "task": [TASK], "laser_values": [StgLibrary.LASER_VALUES] }.get(section,
			[StgLibrary.VALUES, StgLibrary.PLAYER_VALUES, EXTRA_VALUES])
	name = StgLibrary.compiler_name(name)   # This.boss.hp is boss.hp in the tables
	for table in tables:
		if table.has(name):
			return "nothing" if name == "stop" else ("bool" if name.get_slice(".", name.get_slice_count(".") - 1).begins_with("is_") else table[name][0])
	return ""

# hp or PlayerShot.hitbox: { type, name, default }
static func find_setting(name: String) -> Dictionary:
	for cls in StgLibrary.CLASSES if not name.contains(".") else [name.get_slice(".", 0)]:
		for p in StgLibrary.signature(StgLibrary.CLASSES[cls]):
			if p.name == name.trim_prefix(cls + "."):
				return p
	return {}

# How a type is written for a reader
static func type_text(type: String) -> String:
	return type.replace("T", "any") if type in ["T", "T[]"] else type

# " = 0deg", "" for what has no useful one
static func default_text(type: String, value: String) -> String:
	if value == "" or value == "-1":
		return ""
	if type == "bool":
		return " = true" if value == "1" else " = false"
	if StgLibrary.NAMES.has(type):
		if not value.is_valid_int():
			return " = %s.%s" % [type, value]
		var text := EclActions.print_value(value.to_int(), type)
		return " = " + text if text.contains(".") else ""
	if not value.is_valid_int():
		return ""
	return "" if type in ["class", "Point"] else " = " + EclActions.print_value(value.to_int(), type)

# Reports what's missing, and the "See:" that lead nowhere
static func check(docs: Dictionary) -> void:
	var wanted := {
		"classes": StgLibrary.CLASSES.keys() + EXTRA_CLASSES, "engine_methods": [], "language": StgLibrary.HOOKS.keys(),
		"shots": StgLibrary.SHOTS.keys(), "steps": StgLibrary.STEPS.keys(), "groups": StgLibrary.GROUP_METHODS.keys(), "bombs": StgLibrary.BOMB_FUNCTIONS.keys(),
		"event_orders": StgLibrary.EVENT_METHODS.keys(), "playershots": ["fire"], "dialogue": StgLibrary.TALK.keys(), "order": ORDER.keys(), "list": StgLibrary.LIST_METHODS.keys(), "task": TASK.keys(), "laser": StgLibrary.LASER_METHODS.keys(), "laser_values": StgLibrary.LASER_VALUES.keys(), "plane": StgLibrary.PLANE_METHODS.keys(), "decoration": StgLibrary.DECORATION_METHODS.keys(), "stageeffect": StgLibrary.STAGE_EFFECT_METHODS.keys(), "enemy_values": StgLibrary.ENEMY_VALUES.keys(), "event_values": StgLibrary.BULLET_VALUES.keys(),
		"constants": StgLibrary.NAMES.keys(),
		"values": (StgLibrary.VALUES.keys() + StgLibrary.PLAYER_VALUES.keys() + EXTRA_VALUES.keys()).filter(func(v): return not v in ["true", "false", "null"]),
		"settings": [],
	}
	for cls in StgLibrary.ENGINE_METHODS:
		wanted.engine_methods.append_array(StgLibrary.ENGINE_METHODS[cls])
	for cls in StgLibrary.CLASSES:
		wanted.settings.append_array(StgLibrary.signature(StgLibrary.CLASSES[cls]).map(func(p): return p.name))
	for section in ["values", "event_values"]:
		wanted[section] = wanted[section].map(StgLibrary.written)
	for section in wanted:
		for name in wanted[section]:
			if not docs[section].has(name):
				problems.append("%s has no entry in the section %s" % [name, section])
	var functions := {}
	for section in ["movement", "flow", "spawning", "enemies", "attacks", "bullets", "screen", "player_effects", "background", "level", "finding", "drawing", "math"]:
		functions.merge(docs[section])
	for name in StgLibrary.FUNCTIONS.keys() + StgLibrary.MATH.keys() + SPECIAL.keys():
		if not functions.has(name):
			problems.append("%s has no entry" % name)
	for section in docs:
		for name in docs[section]:
			for see in docs[section][name].see:
				if find_entry(docs, see).is_empty():
					problems.append("%s: See: there's no %s" % [docs[section][name].line, see])

# [section, name] of what a "See:" says, [] if there's none
static func find_entry(docs: Dictionary, see: String) -> Array:
	for section in SECTIONS:
		var prefix: String = SECTIONS[section].get("see", "")
		if see.begins_with(prefix) and docs[section].has(see.trim_prefix(prefix)):
			return [section, see.trim_prefix(prefix)]
	return []

# How a "See:" is shown
static func see_text(docs: Dictionary, see: String) -> String:
	var found := find_entry(docs, see)
	if found.is_empty():
		return see
	var after: String = { "steps": " (in a bullet's main)", "settings": " (setting)", "bombs": " (in a bomb)", "event_values": " (in on_burst)" }.get(found[0], "")
	var before: String = { "groups": "Rice.all.", "event_orders": "This.", "enemy_values": "left.", "task": "spiral.", "laser": "beam.", "laser_values": "beam.", "plane": "water.", "decoration": "lantern.", "stageeffect": "mist.", "order": "left.", "list": "spots.", "shots": "Rice.", "playershots": "Needle." }.get(found[0], "")
	return before + found[1] + after
