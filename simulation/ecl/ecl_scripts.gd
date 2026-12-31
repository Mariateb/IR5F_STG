extends RefCounted
class_name ECLScripts

# ---------------------------------------------------------------------------
# The scripts that were compiled (ECLParser.load_ecl), shared by every game:
# the engine reads them from here. Their numbers, and the ones of their texts
# and expressions, are the order they were loaded in.
# ---------------------------------------------------------------------------

# Compiled scripts, shared by the whole game
static var scripts: Array[PackedInt32Array]
# Text used by scripts (spell card names), indexed by the value compiled into CRD
static var strings: PackedStringArray
static var made_from := {}   # number of a string -> what was made from it (TerrainState.read_map)
static var setups := {}      # script and address of a BRS -> its SetupBlock (EclVM.run_setup_block)
static var texts := {}     # number -> text (TXT): the ones kept in variables
# Compiled expressions of every script: at an expression's offset, its length
# then its code (see Expr). Arguments of kind ARG_EXPR hold such an offset.
static var exprs: PackedInt32Array
# Labels of every script (name -> address), indexed like `scripts`
static var script_labels: Array[Dictionary]
# The path of every script, indexed the same: as if it was in res://ecl
static var script_paths: PackedStringArray
# How many of the $32-$63 each script uses, indexed the same (what a CAL saves)
static var script_locals := PackedInt32Array()
# Where the code of each script comes from, indexed the same (ScriptReport)
static var script_lines: Array[ScriptLines]
# The sections each script names (SEC), indexed the same
static var script_sections: Array[PackedStringArray]
# What each script says of its stage before it starts (OPT), indexed the same
static var script_options: Array[PackedStringArray]
# Files already loaded (full path -> script ID), and files being loaded (to catch USE loops)
static var loaded_paths: Dictionary = {}
static var loading_paths: Dictionary = {}

# Every file read for the game: its path (as if it was in res://ecl) -> a
# fingerprint of its text. What a replay compares (Replay.list_changes)
static var read_files := {}

# Script ID and start address packed in one int
const SCRIPT_SHIFT := 1 << 20

# Forgets every loaded script
static func clear() -> void:
	scripts.clear()
	strings.clear()
	texts.clear()
	made_from.clear()
	setups.clear()
	exprs.clear()
	script_labels.clear()
	script_paths.clear()
	script_locals.clear()
	script_sections.clear()
	script_options.clear()
	script_lines.clear()
	ScriptReport.clear()
	read_files.clear()
	loaded_paths.clear()
	loading_paths.clear()

# Test for an option of a loaded script (OPT): "NO_DIFFICULTY", "FULL_POWER"
static func has_option(id: int, option: String) -> bool:
	return id >= 0 and option in script_options[id]

# Notes a file that was just read. The line endings don't count: git changes them
static func note_file(path: String, text: String) -> void:
	read_files[ScriptFolder.built_in(path)] = text.replace("\r\n", "\n").md5_text()

# What a script is, whatever its number: its path ("" for none)
static func script_key(id: int) -> String:
	return script_paths[id] if id >= 0 else ""

# The same for a script and where it starts, packed in an int
static func packed_key(packed: int) -> String:
	@warning_ignore("integer_division")
	return "%s:%d" % [script_key(packed / SCRIPT_SHIFT), packed % SCRIPT_SHIFT] if packed >= 0 else ""
