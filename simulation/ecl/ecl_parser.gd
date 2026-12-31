extends RefCounted
class_name ECLParser

# ---------------------------------------------------------------------------
# Instructions: see ECLInstructions (signatures, argument counts, defaults and
# documentation, all in one table). 3 letters, the first one is the family:
#   M movement, J jumps and subroutines, T threads, B bullet setup,
#   S shots, L lasers, X bullets already fired, E enemies,
#   then REP / END (loop blocks), SET, the spell card / screen instructions
#   (CRD, CEN, SCR), sound (SFX), PAU, and G: the stage background.
# Most arithmetic is done with expressions instead of instructions:
#   $32 = $AIM - deg(30)          (assignment, same as SET)
#   SPF 5 $AIM px(2) 300         (any argument can be an expression)
# ---------------------------------------------------------------------------

const Opcodes := ECLInstructions.Opcodes

# Instructions with a text: the whole rest of the line, or what follows |
const STAGE_OPTIONS := ["NO_DIFFICULTY", "FULL_POWER"]   # OPT (ECLScripts.has_option)
const REST_IS_TEXT := ["ENA", "CGO", "SEC"]
const TEXT_AFTER_BAR := ["DSY", "DCH", "TMP", "RST", "DRT", "PNL", "STT"]

# Instructions that were removed, with what to write instead
const REMOVED := {
	"MREL": "MOV $X+DX $Y+DY FRAMES EASE",
	"JZER": "JMP LABEL VALUE==0", "JEQU": "JMP LABEL A==B", "JLES": "JMP LABEL A<B",
	"JLOP": "REP COUNT ... END (or $A -= 1 and JMP LABEL $A>0)",
	"SAIM": "SPF AMOUNT $AIM SPREAD SPEED",
	"BAIM": "steps: BSQ HOLD AFTER, BSQ SPEED PAU 0, BSQ AIM 0 SPEED",
	"BCHG": "steps: BSQ HOLD AFTER, BSQ LOOK 0 TYPE COLOR",
	"BBNC": "BWL BOUNCE WALLS COUNT", "BWRP": "BWL WRAP WALLS COUNT",
	"XSPD": "XSQ GROUP SPEED 0 SPEED", "XTRN": "XSQ GROUP TURN 0 ANGLE", "XAIM": "XSQ GROUP AIM 0 SPEED",
	"XLOK": "XSQ GROUP LOOK 0 TYPE COLOR", "XPOP": "XSQ GROUP POP 0 VALUE",
	"XSIZ": "XSQ GROUP SIZE FRAMES SIZE", "XALP": "XSQ GROUP FADE FRAMES ALPHA",
	"VADD": "$A += VALUE", "VSUB": "$A -= VALUE", "VMUL": "$A *= VALUE", "VDIV": "$A /= VALUE",
	"VMOD": "$A %= VALUE", "VABS": "$A = abs($A)", "VMIN": "$A = min($A, VALUE)", "VMAX": "$A = max($A, VALUE)",
	"VRND": "$A = rand(MIN, MAX)",
	"GANG": "$A = angle(DX, DY)", "GDST": "$A = dist(DX, DY)", "GSIN": "$A = sin(ANGLE, LENGTH)",
	"GCOS": "$A = cos(ANGLE, LENGTH)", "GPOL": "$A = X + cos(ANGLE, DIST) and $B = Y + sin(ANGLE, DIST)",
}

# Old 3-letter instructions that were removed
const REMOVED_OLD := { "MVR": "MOV $X+DX $Y+DY FRAMES EASE", "JMZ": "JMP LABEL VALUE==0", "JME": "JMP LABEL A==B", "JLT": "JMP LABEL A<B", "JLP": "REP COUNT ... END", "SPH": "SPF AMOUNT $AIM SPREAD SPEED", "BAI": "steps: BSQ HOLD AFTER, BSQ SPEED WAIT 0, BSQ AIM 0 SPEED", "BCH": "steps: BSQ HOLD AFTER, BSQ LOOK 0 TYPE COLOR", "BBN": "BWL BOUNCE WALLS COUNT", "BWR": "BWL WRAP WALLS COUNT", "ADD": "$A += VALUE", "SUB": "$A -= VALUE", "MUL": "$A *= VALUE", "DIV": "$A /= VALUE", "MOD": "$A %= VALUE", "ABS": "$A = abs($A)", "MIN": "$A = min($A, VALUE)", "MAX": "$A = max($A, VALUE)", "RND": "$A = rand(MIN, MAX)", "ANG": "$A = angle(DX, DY)", "DST": "$A = dist(DX, DY)", "SIN": "$A = sin(ANGLE, LENGTH)", "COS": "$A = cos(ANGLE, LENGTH)" }

# ---------------------------------------------------------------------------
# Compiled layout of one instruction:
#   opcode | (argument kinds << 8), then one int per argument (maximum count),
#   then hidden values for a few instructions:
#     REP: address after the matching END, 1 if it loops forever
#     CAL, CAK: number of parameters given
#   Argument kinds take 2 bits each (argument i at bits 2i): ARG_CONST (the
#   int is the value), ARG_VAR (a variable slot), ARG_EXPR (an offset in exprs).
#   CRD compiles to: opcode | kinds, FRAMES, index of the name in `strings`.
#   Labels compile to the address of the instruction after the label.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Points: typing shortcuts for X Y pairs. An argument that is a point becomes
# two arguments (its x, its y) before compiling, so the VM never sees them:
#   (X, Y)             a pair:  MOV ($CX, px(100)) 60
#   @ME @PLAYER ...    named points (POINTS below)
#   polar(ANGLE, LEN)  LEN away at ANGLE: (cos(ANGLE, LEN), sin(ANGLE, LEN))
# They add up: (@CENTER + polar($10, px(80))). A plain number in a point
# expression applies to both coordinates. A point must land on the X of an
# X Y pair in the instruction's signature (X Y, X1 Y1, CX CY...).
# ---------------------------------------------------------------------------

# Named points: x and y
const POINTS := {
	"@ME": ["$X", "$Y"],           # this enemy (an event's bullet)
	"@PLAYER": ["$PX", "$PY"],
	"@CENTER": ["$CX", "$CY"],     # the field's center
	"@PARENT": ["$PARX", "$PARY"], # a slave's master
}

# words with every point argument made into two; reports into error (and
# stops) when a point is wrong or doesn't land on an X Y pair
static func expand_points(words: PackedStringArray, arg_names: PackedStringArray, error: Array) -> PackedStringArray:
	var out := PackedStringArray([words[0]])
	for k in range(1, words.size()):
		var parts := split_point(words[k], error)
		if not error.is_empty():
			return out
		if parts.is_empty():
			out.append(words[k])
			continue
		var at := out.size() - 1   # the argument this point starts at
		if at + 1 >= arg_names.size() or not is_pair(arg_names[at], arg_names[at + 1]):
			error.append("'%s' is a point, but argument %d (%s) isn't the X of an X Y pair" % [words[k], at + 1, arg_names[at] if at < arg_names.size() else "none"])
			return out
		out.append(parts[0])
		out.append(parts[1])
	return out

# True if two argument names are an X and its Y (X Y, X1 Y1, CX CY...)
static func is_pair(a: String, b: String) -> bool:
	var x := a.rfind("X")
	return x != -1 and b == a.left(x) + "Y" + a.substr(x + 1)

# A point argument as [x text, y text], or [] if it isn't a point
static func split_point(text: String, error: Array) -> PackedStringArray:
	var x := ""
	var y := ""
	var is_point := false
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == "@":
			var j := i + 1
			while j < n and is_word_char(text[j]):
				j += 1
			var name := text.substr(i, j - i)
			if not POINTS.has(name):
				error.append("unknown point '%s' (there are %s)" % [name, " ".join(POINTS.keys())])
				return PackedStringArray()
			x += POINTS[name][0]
			y += POINTS[name][1]
			is_point = true
			i = j
		elif is_word_char(c):
			var j := i
			while j < n and is_word_char(text[j]):
				j += 1
			var word := text.substr(i, j - i)
			if j < n and text[j] == "(":
				var close := find_close(text, j)
				if close == -1:
					error.append("missing ) in '%s'" % text)
					return PackedStringArray()
				var inner := text.substr(j + 1, close - j - 1)
				if word == "polar":
					var args := split_commas(inner)
					if args.size() != 2:
						error.append("polar takes an angle and a length: polar(ANGLE, LENGTH)")
						return PackedStringArray()
					x += "cos(%s, %s)" % [args[0], args[1]]
					y += "sin(%s, %s)" % [args[0], args[1]]
					is_point = true
				else:
					x += text.substr(i, close - i + 1)   # a function: the same in both
					y += text.substr(i, close - i + 1)
				i = close + 1
			else:
				x += word
				y += word
				i = j
		elif c == "(":
			var close := find_close(text, i)
			if close == -1:
				error.append("missing ) in '%s'" % text)
				return PackedStringArray()
			var inner := text.substr(i + 1, close - i - 1)
			var parts := split_commas(inner)
			if parts.size() == 2:
				x += "(" + parts[0] + ")"
				y += "(" + parts[1] + ")"
				is_point = true
			elif parts.size() == 1:
				var nested := split_point(inner, error)
				if not error.is_empty():
					return PackedStringArray()
				x += "(" + (nested[0] if not nested.is_empty() else inner) + ")"
				y += "(" + (nested[1] if not nested.is_empty() else inner) + ")"
				is_point = is_point or not nested.is_empty()
			else:
				error.append("a point has two parts: (X, Y), got '%s'" % text)
				return PackedStringArray()
			i = close + 1
		else:
			x += c
			y += c
			i += 1
	return PackedStringArray([x, y]) if is_point else PackedStringArray()

# A letter, digit or _
static func is_word_char(c: String) -> bool:
	return c == "_" or (c >= "A" and c <= "Z") or (c >= "a" and c <= "z") or (c >= "0" and c <= "9")

# Index of the ) closing the ( at open, or -1
static func find_close(text: String, open: int) -> int:
	var depth := 0
	for k in range(open, text.length()):
		if text[k] == "(":
			depth += 1
		elif text[k] == ")":
			depth -= 1
			if depth == 0:
				return k
	return -1

# text split at its top-level commas (not inside parentheses), trimmed
static func split_commas(text: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var current := ""
	for c in text:
		if c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		elif c == "," and depth == 0:
			parts.append(current.strip_edges())
			current = ""
			continue
		current += c
	parts.append(current.strip_edges())
	return parts

# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------

# Path of a USE file
static func resolve_path(from_file: String, name: String) -> String:
	if name.begins_with("res://") or name.begins_with("user://") or name.is_absolute_path():
		return name.simplify_path()
	return (from_file.get_base_dir() + "/" + name).simplify_path()

# Test for a script file: ECL (.txt) or the class language (.ir5f)
static func is_script_file(file_name: String) -> bool:
	return file_name.get_extension() in ["txt", "ir5f"]

# Loads and compiles a script file (once). "res://ecl/packs/petals#Flower": one
# pattern of a pack, over and over
static func load_ecl(path: String) -> int:
	path = ScriptFolder.find(path).simplify_path()   # next to the exe, in an exported game
	if ECLScripts.loaded_paths.has(path):
		return ECLScripts.loaded_paths[path]
	if ECLScripts.loading_paths.has(path):
		push_error("ECL: %s uses itself (USE loop)" % path)
		return -1
	if path.contains("#"):
		var pack := path.get_slice("#", 0).get_file()
		var reader := StgCompiler.new()
		var number := -1
		if reader.compile(path, "use pack \"%s\";" % pack, "%s__%s" % [StgCompiler.pack_info(pack).get("name", ""), path.get_slice("#", 1)]):
			number = compile_file(path, reader.ecl_text(), reader.source_lines())
			ECLScripts.loaded_paths[path] = number
		return number
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ECL: cannot open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return -1
	ECLScripts.loading_paths[path] = true
	var text := file.get_as_text()
	ECLScripts.note_file(path, text)
	var id := -1
	if path.get_extension() == "ir5f":
		# The class language: translated to ECL first (see StgCompiler)
		var compiler := StgCompiler.new()
		if compiler.compile(path, text):
			id = compile_file(path, compiler.ecl_text(), compiler.source_lines())
	else:
		id = compile_file(path, text)
	ECLScripts.loading_paths.erase(path)
	if id != -1:
		ECLScripts.loaded_paths[path] = id
	return id

# Compiles ECL text. source (.ir5f files): where each ECL line comes from, so
# errors point at the .ir5f file
static func compile_file(path: String, text: String, source: ScriptLines = null) -> int:
	if source == null:
		source = ScriptLines.new()
		source.files = PackedStringArray([path])
	var uses: Dictionary = {}  # USE name -> script ID
	ECLExpr.locals_used = 0

	var code_array: PackedInt32Array
	var sections := PackedStringArray()   # the names of its SEC
	var options := PackedStringArray()    # its OPT
	var labels: Dictionary = {}
	# Labels used before they're defined, filled at the end
	var holes: Array = []
	var open_loops: Array = []  # { "pos": hidden end slot, "line": line number }
	var had_errors := false
	var line_count := 0
	var line_index := 0

	for raw_line in text.split("\n"):
		line_index += 1
		line_count = source.line_of(line_index)
		var line := raw_line
		var comment := line.find("#")
		if comment != -1:
			line = line.left(comment)
		line = line.strip_edges()
		if line.is_empty():
			continue
		var where := "ECL %s: " % source.written(line_count)

		# Label
		if line.ends_with(":") and not " " in line:
			var label_name := line.left(-1)
			if labels.has(label_name):
				push_error(where + "duplicate label '%s'" % label_name)
				had_errors = true
			else:
				labels[label_name] = code_array.size()
			continue

		source.add(code_array.size(), line_count)
		var words := ECLExpr.split_words(line)

		# OPT option: what is read of a stage before it starts
		if words[0] == "OPT":
			if words.size() == 2 and words[1] in STAGE_OPTIONS:
				options.append(words[1])
			else:
				push_error(where + "OPT needs one of %s" % ", ".join(STAGE_OPTIONS))
				had_errors = true
			continue

		# USE name file: load another script, for ESP / EBS
		if words[0] == "USE":
			if words.size() < 3:
				push_error(where + "USE needs a name and a file: USE fairy \"fairies.txt\"")
				had_errors = true
				continue
			var use_name: String = words[1]
			var file_name := line.substr(line.find(use_name, 3) + use_name.length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
			var before := ECLExpr.locals_used
			var used := load_ecl(resolve_path(path, file_name))
			ECLExpr.locals_used = before
			if used == -1:
				push_error(where + "could not load '%s'" % file_name)
				had_errors = true
				continue
			uses[use_name] = used
			continue

		# Assignment: $A = expression, $A += expression... (spaces allowed)
		if words.size() >= 3 and words[0].begins_with("$") and ECLExpr.ASSIGN_OPS.has(words[1]):
			var dest := ECLExpr.var_slot(words[0])
			if dest == -1 or dest >= EnemyManager.VAR_COUNT:
				push_error(where + "can only assign to $0-$%d, got '%s'" % [EnemyManager.VAR_COUNT - 1, words[0]])
				had_errors = true
				continue
			var right := line.substr(line.find(words[1], words[0].length()) + words[1].length()).strip_edges()
			if ECLExpr.ASSIGN_OPS[words[1]] != "":
				right = "%s %s (%s)" % [words[0], ECLExpr.ASSIGN_OPS[words[1]], right]
			var error := []
			var compiled := ECLExpr.compile_arg(right, error)
			if not error.is_empty():
				push_error(where + "%s" % error[0])
				had_errors = true
				continue
			code_array.append(Opcodes.SET | (compiled[0] << (8 + 2)))
			code_array.append(dest)
			code_array.append(compiled[1])
			continue

		# TXT NUMBER | "text": not an instruction, what a number kept in a variable says
		if words[0] == "TXT":
			var bar := line.find(" | ")
			if bar == -1 or words.size() < 2 or not words[1].is_valid_int():
				push_error(where + "write it TXT 123 | \"text\"")
				had_errors = true
				continue
			ECLScripts.texts[words[1].to_int()] = line.substr(bar + 3).strip_edges().trim_prefix("\"").trim_suffix("\"")
			continue

		var opcode_name: String = words[0]
		if not Opcodes.has(opcode_name):
			if ECLNames.RENAMED.has(opcode_name):
				push_error(where + "%s is now called %s" % [opcode_name, ECLNames.RENAMED[opcode_name]])
			elif REMOVED.has(opcode_name):
				push_error(where + "%s was removed, write: %s" % [opcode_name, REMOVED[opcode_name]])
			elif REMOVED_OLD.has(opcode_name):
				push_error(where + "%s was removed, write: %s" % [opcode_name, REMOVED_OLD[opcode_name]])
			else:
				push_error(where + "unknown instruction '%s'" % opcode_name)
			had_errors = true
			continue

		# CRD FRAMES Name of the card: everything after FRAMES is the name
		if opcode_name == "CRD":
			if words.size() < 3:
				push_error(where + "CRD needs a duration and a name: CRD 3600 Sign \"Name\"")
				had_errors = true
				continue
			var frames_code: String = words[1]
			var name_start := line.find(frames_code, line.find("CRD") + 3) + frames_code.length()
			var error := []
			var compiled := ECLExpr.compile_arg(frames_code, error)
			if not error.is_empty():
				push_error(where + "CRD duration: %s" % error[0])
				had_errors = true
				continue
			ECLScripts.strings.append(line.substr(name_start).strip_edges())
			code_array.append(Opcodes.CRD | (compiled[0] << 8))
			code_array.append(compiled[1])
			code_array.append(ECLScripts.strings.size() - 1)
			continue

		# ENA Name of the boss: the whole rest of the line is a text
		if opcode_name in REST_IS_TEXT:
			if words.size() < 2:
				push_error(where + "%s needs a text: %s The text" % [opcode_name, opcode_name])
				had_errors = true
				continue
			ECLScripts.strings.append(line.substr(line.find(opcode_name) + 3).strip_edges())
			if opcode_name == "SEC":
				sections.append(ECLScripts.strings[-1])
			code_array.append(Opcodes[opcode_name])
			code_array.append(ECLScripts.strings.size() - 1)
			continue

		# PRT V0 V1 V2 V3 | text: the text goes in the strings
		var print_text := ""
		if opcode_name == "PRT":
			var bar := (line + " ").find(" | ")
			print_text = line.substr(bar + 3)
			words = ECLExpr.split_words(line.left(bar))
			while words.size() <= EclActions.PRINT_VALUES:
				words.append("0")
			words.append(str(ECLScripts.strings.size()))
			ECLScripts.strings.append(print_text)

		# DSY WHO FACE TIME X Y | "text"
		if opcode_name in TEXT_AFTER_BAR:
			var bar := line.find(" | ")
			if bar == -1:
				push_error(where + "%s needs a text: %s ... | \"text\"" % [opcode_name, opcode_name])
				had_errors = true
				continue
			words = ECLExpr.split_words(line.left(bar))
			words.append(str(ECLScripts.strings.size()))
			ECLScripts.strings.append(line.substr(bar + 3).strip_edges().trim_prefix("\"").trim_suffix("\""))

		# Points: (X, Y), @ME, polar(...) become two arguments
		var point_error := []
		words = expand_points(words, ECLInstructions.ARG_NAMES[opcode_name], point_error)
		if not point_error.is_empty():
			push_error(where + point_error[0])
			had_errors = true
			continue

		var given := words.size() - 1
		var limits: Array = ECLInstructions.ARG_COUNT[opcode_name]
		if given < limits[0] or given > limits[1]:
			var expected := str(limits[0]) if limits[0] == limits[1] else "%d to %d" % [limits[0], limits[1]]
			push_error(where + "%s takes %s arguments, got %d" % [opcode_name, expected, given])
			had_errors = true
			continue

		var label_arg: int = ECLInstructions.LABEL_ARG.get(opcode_name, -1)
		var dest_count: int = ECLInstructions.DEST_ARGS.get(opcode_name, 0)
		var defaults: Dictionary = ECLInstructions.DEFAULTS.get(opcode_name, {})
		var opcode_pos := code_array.size()
		code_array.append(Opcodes[opcode_name])
		var kinds := 0

		for arg_index in limits[1]:
			if arg_index >= given:
				code_array.append(defaults.get(arg_index, 0))
				continue
			var code: String = words[arg_index + 1]

			if arg_index == label_arg:
				holes.append({ "pos": code_array.size(), "label": code, "line": line_count })
				code_array.append(-1)
				continue

			if arg_index == ECLInstructions.SCRIPT_ARG.get(opcode_name, -1):
				# NAME (a USE, from its start), NAME.label, or a label of this file
				var dot := code.find(".")
				var use_name := code if dot == -1 else code.left(dot)
				if uses.has(use_name):
					var used: int = uses[use_name]
					var start := 0
					if dot != -1:
						var entry := code.substr(dot + 1)
						if not ECLScripts.script_labels[used].has(entry):
							push_error(where + "'%s' has no label '%s'" % [use_name, entry])
							had_errors = true
						start = ECLScripts.script_labels[used].get(entry, 0)
					code_array.append(used * ECLScripts.SCRIPT_SHIFT + start)
				elif dot != -1:
					push_error(where + "unknown script '%s' (declare it with USE)" % use_name)
					had_errors = true
					code_array.append(0)
				else:
					holes.append({ "pos": code_array.size(), "label": code, "line": line_count, "self": true })
					code_array.append(-1)
				continue

			if arg_index < dest_count:
				var dest := ECLExpr.var_slot(code) if code.begins_with("$") else -1
				if dest == -1 or dest >= EnemyManager.VAR_COUNT:
					push_error(where + "%s must write to $0-$%d, got '%s'" % [opcode_name, EnemyManager.VAR_COUNT - 1, code])
					had_errors = true
					dest = 0
				code_array.append(dest)
				continue

			var error := []
			var compiled := ECLExpr.compile_arg(code, error)
			if not error.is_empty():
				push_error(where + "argument %d of %s ('%s'): %s" % [arg_index + 1, opcode_name, code, error[0]])
				had_errors = true
				code_array.append(0)
				continue
			code_array.append(compiled[1])
			kinds |= compiled[0] << (2 * arg_index)

		code_array[opcode_pos] |= kinds << 8

		# Hidden values
		match opcode_name:
			"REP":
				open_loops.append({ "pos": code_array.size(), "line": line_count })
				code_array.append(-1)                      # patched by the matching END
				code_array.append(1 if given == 0 else 0)  # no count = forever
			"END":
				if open_loops.is_empty():
					push_error(where + "END without REP")
					had_errors = true
				else:
					code_array[open_loops.pop_back().pos] = code_array.size()
			"CAL":
				code_array.append(given - 1)
			"CAK":
				code_array.append(given - 2)
				ECLExpr.locals_used = maxi(ECLExpr.locals_used, words[1].to_int() + given - 2)

	for loop in open_loops:
		push_error("ECL %s: REP is never closed with END" % source.written(loop.line))
		had_errors = true

	var self_id := ECLScripts.scripts.size()   # the ID this script will get
	for hole in holes:
		if labels.has(hole.label):
			code_array[hole.pos] = labels[hole.label] + (self_id * ECLScripts.SCRIPT_SHIFT if hole.has("self") else 0)
		elif hole.has("self"):
			push_error("ECL %s: '%s' is neither a USE name nor a label" % [source.written(hole.line), hole.label])
			had_errors = true
		else:
			push_error("ECL %s: unknown label '%s'" % [source.written(hole.line), hole.label])
			had_errors = true

	if had_errors:
		return -1
	ECLScripts.scripts.append(code_array)
	ECLScripts.script_labels.append(labels)
	ECLScripts.script_paths.append(ScriptFolder.built_in(path))
	ECLScripts.script_sections.append(sections)
	ECLScripts.script_options.append(options)
	ECLScripts.script_lines.append(source)
	ECLScripts.script_locals.append(clampi(ECLExpr.locals_used, maxi(EnemyManager.EVENT_VARS, EnemyManager.THREAD_PARAMS), EnemyManager.LOCAL_VARS))
	return ECLScripts.scripts.size() - 1
