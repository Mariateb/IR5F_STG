extends SceneTree
# Writes ecl/stg_reference.html, the reference of the .ir5f language: the text
# of tools/stg_reference_template.html, with the documentation of tools/docs/
# (read by tools/language_docs.gd). Run after changing any of them:
#   godot --headless --path . -s tools/write_stg_reference.gd
# Something in StgLibrary that isn't documented is reported as an error.

const LanguageDocs := preload("language_docs.gd")
const TEMPLATE := "res://tools/stg_reference_template.html"
const OUTPUT := "res://ecl/stg_reference.html"
const FUNCTION_SECTIONS := ["shots", "movement", "flow", "spawning", "enemies", "dialogue", "attacks", "bullets", "playershots", "bombs", "screen", "player_effects", "background", "level", "finding", "drawing", "event_orders", "steps", "groups", "math", "task", "laser", "plane", "decoration", "stageeffect", "list"]

var docs := {}
var missing := 0

func _init() -> void:
	docs = LanguageDocs.build()
	for problem in LanguageDocs.problems:
		report(problem)
	var text := FileAccess.get_file_as_string(TEMPLATE)
	for section in FUNCTION_SECTIONS:
		var html := ""
		for name in docs[section]:
			html += entry_html(section, name)
		text = text.replace("{{%s}}" % section, html)
	# One entry anywhere in the text: {{entry:language/on_hp}}
	for found in RegEx.create_from_string("\\{\\{entry:(\\w+)/([\\w.]+)\\}\\}").search_all(text):
		if docs.get(found.get_string(1), {}).has(found.get_string(2)):
			text = text.replace(found.get_string(), entry_html(found.get_string(1), found.get_string(2)))

	text = text.replace("{{values}}", values_html(["values", "event_values"], StgLibrary.VALUES.keys() + StgLibrary.BULLET_VALUES.keys()))
	text = text.replace("{{player_values}}", values_html(["values"], StgLibrary.PLAYER_VALUES.keys()))
	text = text.replace("{{enemy_values}}", values_html(["enemy_values"], StgLibrary.ENEMY_VALUES.keys(), "left."))
	text = text.replace("{{laser_values}}", values_html(["laser_values"], StgLibrary.LASER_VALUES.keys(), "beam."))
	text = text.replace("{{enemy_orders}}", ", ".join(StgLibrary.ENEMY_ORDERS.map(func(n): return "<code>%s</code>" % n)))
	for cls in StgLibrary.CLASSES:
		text = text.replace("{{settings:%s}}" % cls, settings_html(cls))

	var constants := ""
	for prefix in docs.constants:
		constants += "<tr id=\"%s\"><td><code>%s.</code></td><td>%s</td><td>%s</td></tr>\n" % [prefix, prefix, summary(docs.constants[prefix]),
				" ".join(docs.constants[prefix].get("names", []).map(func(n): return "<code>%s</code>" % n))]
	text = text.replace("{{constants}}", "<table>\n<tr><th>Prefix</th><th></th><th>Names</th></tr>\n%s</table>" % constants)

	# The template's own code, colored like the entries' examples
	for found in RegEx.create_from_string("(?s)<pre><code>(.*?)</code></pre>").search_all(text):
		var code := found.get_string(1).replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&")
		text = text.replace(found.get_string(), "<pre class=\"example\">%s</pre>" % highlight(code))

	if text.contains("{{"):
		report("the template has an unknown {{section}}: " + text.substr(text.find("{{"), 30))
	if missing > 0:
		quit(1)
		return
	var file := FileAccess.open(OUTPUT, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	print("wrote ", OUTPUT)
	quit()

# Reports something to fix
func report(message: String) -> void:
	push_error("write_stg_reference: " + message)
	missing += 1

# The table of some values, each once
func values_html(sections: Array, names: Array, before := "") -> String:
	var rows := ""
	var seen := []
	for section in sections:
		for name in names.map(StgLibrary.written):   # This.hp, as scripts write it
			if docs[section].has(name) and not name in seen:
				seen.append(name)
				rows += "<tr><td><code>%s%s</code></td><td><var>%s</var></td><td>%s</td></tr>\n" % [before, name, docs[section][name].sig.get_slice(" ", 0), summary(docs[section][name])]
	return "<table>\n<tr><th>Value</th><th>Type</th><th></th></tr>\n%s</table>" % rows

# The table of a class's settings
func settings_html(cls: String) -> String:
	var rows := ""
	for p in StgLibrary.signature(StgLibrary.CLASSES[cls]):
		var entry: Dictionary = docs.settings.get("%s.%s" % [cls, p.name], docs.settings.get(p.name, {}))
		if not entry.is_empty():
			rows += "<tr><td><code>%s</code></td><td><var>%s</var></td><td>%s</td></tr>\n" % [p.name, p.type, summary(entry)]
	return "<table>\n<tr><th>Setting</th><th>Type</th><th></th></tr>\n%s</table>" % rows

# What comes before an entry's example and parameters, and its notes
func summary(entry: Dictionary) -> String:
	return " ".join(entry.intro.map(func(b): return to_html(b[1])) + entry.notes.map(to_html))

# Where each section's entries belong, shown above their declaration
const SECTION_NAMES := {
	"language": "Language", "engine_methods": "Methods the engine calls", "classes": "Classes",
	"movement": "Enemies: movement", "flow": "Waiting and flow", "spawning": "Spawning", "enemies": "Enemies",
	"dialogue": "Dialogue", "attacks": "Attacks", "bullets": "Bullets and lasers", "screen": "Screen, sound and music",
	"player_effects": "Effects on the player", "background": "Background", "level": "Levels and walls",
	"finding": "Finding things", "drawing": "Drawing", "math": "Math", "shots": "Firing",
	"groups": "Bullets already fired", "steps": "Bullet steps", "event_orders": "Bullet events",
	"playershots": "Player shots", "bombs": "Bombs", "order": "Enemies in variables", "enemy_values": "Enemies in variables",
	"task": "Tasks", "laser": "Lasers in variables", "laser_values": "Lasers in variables", "plane": "Planes of the background", "decoration": "Objects of the background", "stageeffect": "Effects of the background", "list": "Lists",
	"values": "Values", "event_values": "Bullet events", "constants": "Constants", "settings": "Settings",
}
# Sections whose entries are functions: they get a Return value
const CALLABLE := ["movement", "flow", "spawning", "enemies", "dialogue", "attacks", "bullets", "screen", "player_effects", "background", "level", "finding", "drawing", "math", "shots", "groups", "steps", "event_orders", "playershots", "bombs", "order", "laser", "plane", "decoration", "stageeffect", "list"]
const DECLARATION_WIDTH := 64   # longer declarations get one parameter per line

# A whole entry, laid out like a page of cppreference.com: its name, its
# declaration, what it does, then Parameters, Return value, Notes, Example, See also
func entry_html(section: String, name: String) -> String:
	var entry: Dictionary = docs[section][name]
	var title: String = LanguageDocs.SECTIONS[section].get("shown", "") + name
	var where: String = LanguageDocs.SECTIONS[section].get("in", "")
	var html := "<h4 class=\"entry-title\">%s</h4>\n" % title.xml_escape()
	html += "<table class=\"dcl\">\n<tr class=\"dcl-where\"><td>Defined in <span>%s</span>%s</td></tr>\n" % [SECTION_NAMES.get(section, section), "" if where == "" else " &middot; " + where]
	html += "<tr><td><pre>%s</pre></td></tr>\n</table>\n" % declaration_html(section, entry)
	for block in entry.intro:
		html += block_html(block)
	if not entry.params.is_empty():
		html += "<h5>Parameters</h5>\n<table class=\"par\">\n"
		for param in entry.params:
			var words: PackedStringArray = param[0].get_slice(" = ", 0).split(" ")
			html += "<tr><td class=\"par-name\">%s</td><td class=\"par-dash\">-</td><td>%s</td></tr>\n" % [words[-1].xml_escape(), to_html(param[1])]
		html += "</table>\n"
	if section in CALLABLE:
		var result: String = entry.sig.get_slice(" -> ", 1) if entry.sig.contains(" -> ") else ""
		html += "<h5>Return value</h5>\n<p>%s</p>\n" % ("(none)" if result == "" else "A value of type <code>%s</code>." % result.xml_escape() if not result.contains(" ") else result.xml_escape())
	if not entry.notes.is_empty():
		html += "<h5>Notes</h5>\n" + "".join(entry.notes.map(func(n): return "<p>%s</p>\n" % to_html(n)))
	var shown_example := false
	for block in entry.more:
		if block[0] == "code" and not shown_example:
			html += "<h5>Example</h5>\n"
			shown_example = true
		html += block_html(block)
	if not entry.see.is_empty():
		html += "<h5>See also</h5>\n<table class=\"see\">\n%s</table>\n" % "".join(entry.see.map(see_row))
	return "<div class=\"entry\" id=\"%s\">\n%s</div>\n" % [find_id(section, name), html]

# The declaration: result type first, as in C++, one parameter per line when it's long
func declaration_html(section: String, entry: Dictionary) -> String:
	var sig: String = entry.sig
	if not section in CALLABLE or not sig.contains("("):
		return highlight(sig + ("" if sig.ends_with(";") or sig.ends_with("}") else ";"))
	var result := sig.get_slice(" -> ", 1) if sig.contains(" -> ") else "void"
	if result.contains(" "):   # "one after the other"
		result = "auto"
	var call := sig.get_slice(" -> ", 0)
	var head := call.left(call.find("(") + 1)
	var inside := call.substr(head.length(), call.length() - head.length() - 1)
	var line := "%s %s%s);" % [result, head, inside]
	if line.length() <= DECLARATION_WIDTH or inside == "":
		return highlight(line)
	var params := inside.split(", ")
	return highlight("%s %s\n    %s );" % [result, head, ",\n    ".join(params)])

func see_row(see: String) -> String:
	var found := LanguageDocs.find_entry(docs, see)
	var first := ""
	if not found.is_empty():
		var entry: Dictionary = docs[found[0]][found[1]]
		var texts: Array = entry.intro.filter(func(b): return b[0] == "text")
		if not texts.is_empty():
			first = texts[0][1].get_slice(". ", 0).trim_suffix(".") + "."
	return "<tr><td>%s</td><td>%s</td></tr>\n" % [see_html(see), to_html(first)]

# Code colored like cppreference: keywords, types, numbers, texts, comments
const KEYWORDS := ["class", "struct", "enum", "const", "use", "pack", "public", "protected", "private", "pack_private", "abstract", "interface", "is", "void", "this", "super", "true", "false", "null", "boss", "parent", "stage", "if", "else", "switch", "case", "default", "for", "in", "while", "forever", "every", "repeat", "break", "continue", "return", "timeline", "at", "beat", "mirrored", "stop_time", "auto"]
const TYPES := ["int", "bool", "Length", "Angle", "Frames", "Scale", "Point", "Text", "text", "class", "method", "any"]
static var code_pieces := RegEx.create_from_string("(//[^\\n]*)|(\"[^\"\\n]*\"|'[^'\\n]*')|(\\b\\d+(?:\\.\\d+)?(?:px|deg|beats?|f|s|x)?\\b)|([A-Za-z_]\\w*)|([^A-Za-z_\\d/\"']+|.)")
func highlight(code: String) -> String:
	var html := ""
	for found in code_pieces.search_all(code):
		var piece := found.get_string().xml_escape()
		if found.get_string(1) != "":
			html += "<span class=\"co\">%s</span>" % piece
		elif found.get_string(2) != "":
			html += "<span class=\"st\">%s</span>" % piece
		elif found.get_string(3) != "":
			html += "<span class=\"nu\">%s</span>" % piece
		elif found.get_string(4) != "" and found.get_string(4) in KEYWORDS:
			html += "<span class=\"kw\">%s</span>" % piece
		elif found.get_string(4) != "" and (found.get_string(4) in TYPES or StgLibrary.CLASSES.has(found.get_string(4)) or StgLibrary.NAMES.has(found.get_string(4))):
			html += "<span class=\"ty\">%s</span>" % piece
		else:
			html += piece
	return html

# Where an entry is in the page
func find_id(section: String, name: String) -> String:
	return name if not LanguageDocs.SECTIONS[section].has("see") else "%s_%s" % [section, name]

func see_html(see: String) -> String:
	var found := LanguageDocs.find_entry(docs, see)
	var shown := "<code>%s</code>" % LanguageDocs.see_text(docs, see)
	return "<a href=\"#%s\">%s</a>" % [find_id(found[0], found[1]), shown] if found[0] in FUNCTION_SECTIONS + ["constants"] else shown

func block_html(block: Array) -> String:
	if block[0] == "text":
		return "<p>%s</p>\n" % to_html(block[1])
	return "<pre class=\"example\">%s</pre>\n" % highlight(block[1].replace("\t", "    "))

# `code` and **bold**
func to_html(text: String) -> String:
	text = RegEx.create_from_string("`([^`]+)`").sub(text.xml_escape(), "<code>$1</code>", true)
	return RegEx.create_from_string("\\*\\*([^*]+)\\*\\*").sub(text, "<b>$1</b>", true)
