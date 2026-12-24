extends RefCounted
class_name StgWarnings

# ---------------------------------------------------------------------------
# What's allowed in a script, but is probably a mistake. Read over the parsed
# script, as it was written, before it's compiled; a warning never stops it.
#
#   unused        a variable or a parameter never used, a field never read, a
#                 method nothing calls, a class, a struct, an enum, an interface
#                 or a bullet that nothing names
#   unreachable   code after a return, a break, a continue or an endless forever
#   switch        a switch on an enum that forgets some of its values
#   shadow        a variable with the name of a field
#   redundant     x = x, a == a, a condition that's always true or always false
#
#   // ok: unused, shadow          at the end of a line: not these, on this line
#   // ok in this file: shadow     not this one, in the whole file
#
# Uses are looked for by name, in every file of the script: a name used
# anywhere counts, so what's reported is really unused. Only the script's own
# files are reported, not those of the packs it uses.
# ---------------------------------------------------------------------------

const NAMES := ["unused", "unreachable", "switch", "shadow", "redundant"]
const COMPARISONS := ["==", "!=", "<", "<=", ">", ">="]

var compiler: StgCompiler   # says where the lines are, takes the warnings
var home := ""              # the pack being played, "" for a script
var classes := {}           # name -> its node
var interfaces := {}        # name -> its node
var enums := {}             # name -> its values
var read := {}              # names read somewhere: fields, constants
var called := {}            # names of methods called or started somewhere
var fields := {}            # the fields of the class being checked
var scopes := []            # local variables: name -> { node, what, read, written }, the innermost last

# Checks a parsed script. p_home: see StgCompiler.home_pack
func check(tree: Array, p_compiler: StgCompiler, p_home: String) -> void:
	compiler = p_compiler
	home = p_home
	check_comments()
	interfaces = StgContracts.interfaces_in(tree)
	for node in tree:
		if node.n == "class":
			classes[node.name] = node
		elif node.n == "enum":
			enums[node.name] = node.values
	for node in tree:
		match node.n:
			"class": check_class(node)
			"function":
				fields = {}
				check_function(node, true)
			"const", "var": check_value(node.value)
	for node in tree:
		match node.n:
			"class":
				check_members_used(node)
			"interface":
				for method in node.methods.values():
					if not is_offered(node) and not called.has(method.name):
						warn(method.line, "unused", "nothing starts %s()" % method.name)
			"function":
				if not is_offered(node) and not called.has(node.name):
					warn(node.line, "unused", "nothing calls %s()" % node.name)
			"const":
				if not is_offered(node) and not read.has(node.name):
					warn(node.line, "unused", "%s is never used" % node.name)

	note_unused_names(tree)

# Finds the classes, structs, enums, interfaces and one-line bullets that no
# other part of the script names. The compiler reports them (warn_unused): it
# knows which class is the one being played
func note_unused_names(tree: Array) -> void:
	var parts := {}   # word -> how many parts of the script have it, the one it's the name of included
	for node in tree:
		var texts := {}
		gather_texts(node, texts)
		var words := {}
		for text: String in texts:
			for found in WORD.search_all(text):
				words[found.get_string()] = true
		for word in words:
			parts[word] = parts.get(word, 0) + 1
	for node in tree:
		if node.n in ["class", "struct", "enum", "interface", "var"] and not is_offered(node) and parts[node.name] < 2 and not is_silenced(node.line, "unused"):
			compiler.unused[node.name] = node.line

static var WORD := RegEx.create_from_string("[A-Za-z_]\\w*")

# Every text in a part of the script: names, paths, types...
static func gather_texts(value: Variant, texts: Dictionary) -> void:
	if value is String:
		texts[value] = true
	elif value is Array:
		for item in value:
			gather_texts(item, texts)
	elif value is Dictionary:
		for key in value:
			gather_texts(key, texts)
			gather_texts(value[key], texts)

# Reports something, unless its line or its file says it's ok
func warn(line: int, name: String, message: String) -> void:
	if not is_silenced(line, name):
		compiler.warn(line, name, message)

# Test for a warning that isn't shown: its line, its file or its pack says so
@warning_ignore("integer_division")
func is_silenced(line: int, name: String) -> bool:
	return not is_reported(line) or name in compiler.silenced.get(line, []) or compiler.silenced_in_file.get(line / StgCompiler.LINES_PER_FILE, {}).has(name)

# Test for a line of the script's own files, not of a pack it uses
func is_reported(line: int) -> bool:
	var pack := compiler.pack_at(line)
	return pack == home or (home == "" and pack == compiler.pack_at(1))

# The // ok: comments that name something else
func check_comments() -> void:
	for line in compiler.silenced:
		for name in compiler.silenced[line]:
			check_comment(line, name)
	for file in compiler.silenced_in_file:
		for name in compiler.silenced_in_file[file]:
			check_comment(compiler.silenced_in_file[file][name], name)

func check_comment(line: int, name: String) -> void:
	if not name in NAMES and is_reported(line):
		compiler.warn(line, "ok", "there's no warning called '%s'%s (there are: %s)" % [name, StgCompiler.did_you_mean(name, NAMES), ", ".join(NAMES)])

# ---------------------------------------------------------------------------
# Classes and methods
# ---------------------------------------------------------------------------

# A class and the ones it extends, itself first
func parents(cls: String) -> Array:
	var list := []
	while classes.has(cls) and not cls in list:
		list.append(cls)
		cls = classes[cls].parent
	return list

# Test for a method that the engine calls
func is_engine_method(cls: String, name: String) -> bool:
	var kind: String = classes[parents(cls)[-1]].parent
	return name in StgLibrary.ENGINE_METHODS.get(kind, []) or (kind == "Curve" and name == "get_point")

# Test for a method that another class has too, up or down: its parameters are
# the ones they agreed on
func is_shared(cls: String, name: String) -> bool:
	return classes.keys().any(func(c): return c != cls and classes[c].methods.has(name) and (c in parents(cls) or cls in parents(c)))

# Test for a method that an interface or an abstract parent asks for
func is_asked(cls: String, name: String) -> bool:
	return StgContracts.kinds_of(cls, classes, interfaces).any(func(c):
		if interfaces.has(c):
			return interfaces[c].methods.has(name)
		return c != cls and classes[c].methods.has(name) and classes[c].methods[name].get("is_abstract", false))

# Test for something that code outside this script may use: it's in a file made
# to be used by others
func is_offered(member: Dictionary) -> bool:
	match StgVisibility.word_of(member):
		"private": return false
		"pack_private": return home == ""   # the whole pack isn't read
	return home != "" or member.line >= StgCompiler.LINES_PER_FILE or compiler.pack_at(member.line) != ""

func check_class(node: Dictionary) -> void:
	fields = {}
	for c in parents(node.name):
		for f in classes[c].fields:
			if f.n == "var" and (c == node.name or StgVisibility.word_of(f) != "private"):
				fields[f.name] = c
	for f in node.fields:
		check_value(f.value)
	for setting in node.settings.values():
		check_value(setting.value)
	for method in node.methods.values():
		if not method.get("is_abstract", false):
			check_function(method, not is_engine_method(node.name, method.name) and not is_shared(node.name, method.name) and not is_asked(node.name, method.name))

# The fields nothing reads and the methods nothing calls
func check_members_used(node: Dictionary) -> void:
	for f in node.fields:
		if not is_offered(f) and not read.has(f.name):
			warn(f.line, "unused", "%s is never read" % (f.name if f.n == "const" else "This." + f.name))
	for method in node.methods.values():
		if not is_offered(method) and not called.has(method.name) and not is_engine_method(node.name, method.name) and not is_asked(node.name, method.name):
			warn(method.line, "unused", "nothing calls %s()" % method.name)

# has_own_params: its parameters are its own choice
func check_function(method: Dictionary, has_own_params: bool) -> void:
	scopes = [{}]
	for p in method.params:
		check_value(p.default)
		declare(p.name, method.line, "the parameter %s of %s()" % [p.name, method.name], has_own_params)
	check_block(method.body)
	close_scope()

# ---------------------------------------------------------------------------
# Variables
# ---------------------------------------------------------------------------

func declare(name: String, line: int, what := "", is_checked := true) -> void:
	if not name.is_valid_identifier():   # made by the parser (a timeline's)
		is_checked = false
	elif fields.has(name):
		warn(line, "shadow", "%s has the name of a field of %s: This.%s is the field, %s alone is this one" % [name, fields[name], name, name])
	scopes[-1][name] = { "line": line, "what": what if what != "" else name, "is_read": not is_checked, "is_written": false }

# The variable a name means here, {} if it isn't one
func find_local(name: String) -> Dictionary:
	for k in range(scopes.size() - 1, -1, -1):
		if scopes[k].has(name):
			return scopes[k][name]
	return {}

# Leaves a scope: its variables that nothing read
func close_scope() -> void:
	for entry in scopes.pop_back().values():
		if not entry.is_read:
			warn(entry.line, "unused", "%s %s" % [entry.what, "is given values that nothing reads" if entry.is_written else "is never used"])

# ---------------------------------------------------------------------------
# Statements
# ---------------------------------------------------------------------------

func check_block(body: Array) -> void:
	scopes.append({})
	var leaving := {}   # what never lets the code go further
	for node in body:
		if not leaving.is_empty() and not (node.n == "block" and node.body.is_empty()):
			warn(node.line, "unreachable", "this never runs: the %s of line %d %s" % [leaving.n, leaving.line % StgCompiler.LINES_PER_FILE, "never ends" if leaving.n == "forever" else "leaves before it"])
			leaving = {}
			check_statement(node)
			continue
		check_statement(node)
		if leaving.is_empty():
			leaving = find_leaving(node)
	close_scope()

# The statement in this one after which nothing runs, {} if there's none
func find_leaving(node: Dictionary) -> Dictionary:
	match node.n:
		"return", "break", "continue":
			return node
		"forever":
			return {} if StgCompiler.has_break(node.body) else node
		"block", "stop", "mirrored":
			for inner in node.body:
				var found := find_leaving(inner)
				if not found.is_empty():
					return found
		"if":
			for inner in node.body:
				if not find_leaving(inner).is_empty():
					for other in node.other:
						var found := find_leaving(other)
						if not found.is_empty():
							return found
	return {}

func check_statement(node: Dictionary) -> void:
	match node.get("n"):
		"var", "const":
			check_value(node.value)
			declare(node.name, node.line)
			return
		"assign", "set_item":
			check_assign(node)
			return
		"for":
			scopes.append({})
			if not node.first.is_empty():
				check_statement(node.first)
			check_condition(node.test)
			check_value(node.test)
			if not node.step.is_empty():
				check_statement(node.step)
			check_block(node.body)
			close_scope()
			return
		"each", "options":
			check_value(node.get("over", {}))
			scopes.append({})
			declare(node.name, node.line)
			check_block(node.body)
			close_scope()
			return
		"if", "while":
			check_condition(node.test)
		"switch":
			check_switch(node)
	note_path(node)
	for key in node:
		if key in StgThis.BLOCKS:
			check_block(node[key])
		elif key == "cases":
			for c in node.cases:
				check_value(c.values)
				check_block(c.body)
		else:
			check_value(node[key])

# x = 3; x += 1; This.anger = 3; spots[2] = 5: what changes isn't read
func check_assign(node: Dictionary) -> void:
	var steps: PackedStringArray = node.path.split(".")
	var local := find_local(steps[0])
	if not local.is_empty():
		local.is_written = true
		if steps.size() > 1:   # left.anger = 3 uses left
			local.is_read = true
	for step in steps.slice(0, -1):
		read[step] = true
	check_value(node.get("index", {}))
	check_value(node.value)
	if node.n == "assign" and node.op == "=" and node.value.get("n") == "name" and node.value.path == node.path:
		warn(node.line, "redundant", "%s = %s changes nothing" % [node.path, node.path])

# switch (mood) { case Mood.CALM: ... } without the other moods, or a default
func check_switch(node: Dictionary) -> void:
	var type := ""
	var there := []
	for c in node.cases:
		if c.is_default:
			return
		for value in c.values:
			var path: String = value.get("path", "")
			if enums.has(path.get_slice(".", 0)):
				type = path.get_slice(".", 0)
				there.append(path.get_slice(".", 1))
	if type == "":
		return
	var missing: Array = enums[type].filter(func(v): return not v in there)
	if not missing.is_empty():
		warn(node.line, "switch", "this switch has no case for %s, and no default" % ", ".join(missing.map(func(v): return "%s.%s" % [type, v])))

# ---------------------------------------------------------------------------
# Expressions
# ---------------------------------------------------------------------------

# Inside an expression (or a list of them)
func check_value(value: Variant) -> void:
	if value is Array:
		for item in value:
			check_value(item)
	elif value is Dictionary:
		if value.has("n") and (value.has("body") or value.n in ["var", "const", "assign", "set_item"]):
			check_statement(value)
			return
		note_path(value)
		if value.get("n") == "choice":
			check_condition(value.test)
		elif value.get("n") == "binary" and value.op in COMPARISONS and is_same_code(value.a, value.b):
			warn(value.line, "redundant", "both sides of this %s are the same" % value.op)
		for key in value:
			check_value(value[key])

# Notes what a path uses: the variable, field or method of each of its steps
func note_path(node: Dictionary) -> void:
	if not node.get("path") is String:
		return
	var steps: PackedStringArray = node.path.split(".")
	var local := find_local(steps[0])
	if not local.is_empty() and not (steps.size() == 1 and node.n == "call"):
		local.is_read = true
	for step in steps:
		read[step] = true
		called[step] = true
	if node.get("member", "") != "":   # guards[i].anger
		read[node.member] = true

# A condition made of plain values only: always true, or always false
func check_condition(test: Dictionary) -> void:
	if test.is_empty() or (test.n == "binary" and is_same_code(test.a, test.b)):   # reported already
		return
	var value = plain_value(test)
	if value != null:
		warn(test.line, "redundant", "this condition is always %s" % ("true" if value else "false"))

# The value of an expression with only plain numbers, true and false. null: it
# has something else
static func plain_value(node: Dictionary) -> Variant:
	match node.get("n"):
		"number":
			return node.v * (60.0 if node.unit == "s" else 1.0)
		"name":
			return { "true": 1.0, "false": 0.0 }.get(node.path)
		"unary":
			var v = plain_value(node.a)
			if v == null:
				return null
			return -v if node.op == "-" else float(v == 0.0)
		"binary":
			var a = plain_value(node.a)
			var b = plain_value(node.b)
			if a == null or b == null:
				return null
			if "deg" in [node.a.get("unit"), node.b.get("unit")] and node.op in ["==", "!="]:   # 360deg is 0deg
				return float((fposmod(a - b, 360.0) == 0.0) == (node.op == "=="))
			match node.op:
				"==": return float(a == b)
				"!=": return float(a != b)
				"<": return float(a < b)
				"<=": return float(a <= b)
				">": return float(a > b)
				">=": return float(a >= b)
				"&&": return float(a != 0.0 and b != 0.0)
				"||": return float(a != 0.0 or b != 0.0)
	return null

# Test for the same expression written twice. A call can give two different
# values: never the same
static func is_same_code(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(i): return is_same_code(a[i], b[i]))
	if not a is Dictionary or not b is Dictionary:
		return typeof(a) == typeof(b) and a == b
	if a.get("n") != b.get("n") or a.get("n") == "call" or a.size() != b.size():
		return false
	return a.keys().all(func(key): return key == "line" or (b.has(key) and is_same_code(a[key], b[key])))
