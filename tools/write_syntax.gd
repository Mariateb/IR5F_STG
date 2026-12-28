extends SceneTree
# Writes what editors know about .ir5f scripts, read from StgLibrary and
# the documentation in tools/docs/ (run after changing either):
#   godot --headless --path . -s tools/write_syntax.gd
# - the words to color: addons/ir5f/words.json (Godot's script editor) and
#   tools/vscode-ir5f/syntaxes/ir5f.tmLanguage.json (VS Code)
# - what to show on hover: docs.json in both folders

const GODOT := "res://addons/ir5f/words.json"
const VSCODE := "res://tools/vscode-ir5f/syntaxes/ir5f.tmLanguage.json"
const GODOT_DOCS := "res://addons/ir5f/docs.json"
const VSCODE_DOCS := "res://tools/vscode-ir5f/docs.json"
const FILES := [GODOT, VSCODE, GODOT_DOCS, VSCODE_DOCS]

const KEYWORDS := ["class", "enum", "struct", "timeline", "beat", "const", "use", "void", "This", "super", "true", "false", "null",
	"stop_time", "mirrored", "pack", "public", "protected", "private", "pack_private", "abstract", "interface", "is"]
const CONTROL := ["if", "else", "switch", "case", "default", "for", "in", "while", "forever", "every", "repeat", "break", "continue", "return"]

func _init() -> void:
	for path in FILES:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text_of(path))
		file.close()
		print("wrote ", path)
	quit()

# What one of the files should hold (the stg test compares it)
static func text_of(path: String) -> String:
	if path in [GODOT_DOCS, VSCODE_DOCS]:
		return JSON.stringify(load("res://tools/hover_docs.gd").build(), "\t", false) + "\n"
	return JSON.stringify(words() if path == GODOT else grammar(words()), "\t", false) + "\n"

static func words() -> Dictionary:
	var classes := StgLibrary.CLASSES.keys() + StgLibrary.NAMES.keys() + ["Player", "Field", "Screen", "Panel", "Background", "Bezier", "Option", "Sprite", "Task", "Group", "Laser", "Plane", "Decoration", "StageEffect", "Camera", "Rules", StgLibrary.TEAM_CARD]
	var types := StgLibrary.VALUE_TYPES + ["Point", "bool", "Text"]
	var lists := { "keywords": KEYWORDS, "control": CONTROL, "types": types, "classes": classes }
	for key in lists:
		var once := {}
		for word in lists[key]:
			once[word] = true
		lists[key] = once.keys()
	return lists

# The same as a TextMate grammar
static func grammar(list: Dictionary) -> Dictionary:
	var any := func(group: String) -> String: return "\\b(?:%s)\\b" % "|".join(list[group])
	return {
		"$schema": "https://raw.githubusercontent.com/martinring/tmlanguage/master/tmlanguage.json",
		"name": "IR5F", "scopeName": "source.ir5f", "fileTypes": ["ir5f"],
		"patterns": [
			{ "name": "comment.line.double-slash.ir5f", "match": "//.*$" },
			{ "name": "comment.block.ir5f", "begin": "/\\*", "end": "\\*/" },
			{ "name": "string.quoted.double.ir5f", "match": "\"[^\"]*\"" },
			{ "name": "string.quoted.single.ir5f", "match": "'[^']*'" },
			{ "match": "\\b(\\d+(?:\\.\\d+)?)(px|deg|f|s|x|beats?)?\\b", "captures": {
				"1": { "name": "constant.numeric.ir5f" }, "2": { "name": "keyword.other.unit.ir5f" } } },
			{ "match": "\\b(class)\\s+(\\w+)(?:\\s*(:)\\s*(\\w+))?", "captures": {
				"1": { "name": "storage.type.class.ir5f" }, "2": { "name": "entity.name.type.class.ir5f" },
				"4": { "name": "entity.other.inherited-class.ir5f" } } },
			{ "name": "keyword.control.ir5f", "match": any.call("control") },
			{ "name": "keyword.other.ir5f", "match": any.call("keywords") },
			{ "name": "storage.type.ir5f", "match": any.call("types") },
			{ "name": "support.class.ir5f", "match": any.call("classes") },
			{ "name": "variable.other.constant.ir5f", "match": "\\b[A-Z][A-Z0-9_]+\\b" },
			{ "name": "entity.name.type.ir5f", "match": "\\b[A-Z]\\w*\\b" },
			{ "name": "entity.name.function.ir5f", "match": "\\b[a-z_]\\w*(?=\\s*\\()" },
			{ "match": "\\b([a-z_]\\w*)\\s*(=)(?!=)", "captures": {
				"1": { "name": "variable.parameter.ir5f" }, "2": { "name": "keyword.operator.ir5f" } } },
			{ "name": "keyword.operator.ir5f", "match": "[-+*/%=<>!&|?]+" },
		],
	}
