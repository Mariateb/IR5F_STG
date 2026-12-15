extends RefCounted
class_name StgThis

# ---------------------------------------------------------------------------
# What belongs to the object is written with This, so a name alone is always
# a local variable, a parameter, a constant or something built in:
#   int anger = 0;                 a field
#   void main() {
#       This.anger += 1;           the field
#       int anger = 3;             a local, which is fine
#       This.spiral(2px);          a method of the class
#       start(This.spiral);
#       move_to(This.boss, 60f);   the boss, the parent, the stage
#   }
#   const int ARMS = 4;            constants are written in capitals, without This
# This checks the parsed script before it's compiled, and turns This.boss,
# This.parent and This.stage into the names the compiler reads (boss...).
# (The parser turns This into this: the compiler's own spelling.)
# ---------------------------------------------------------------------------

const RELATIVES := ["boss", "parent", "stage"]           # This.boss: whose the object is
const BLOCKS := ["body", "other"]                        # keys of a node that hold statements
const PATHS := ["name", "assign", "index", "set_item"]   # nodes whose path names a variable
const CAPITALS := "^[A-Z][A-Z0-9_]*$"

var fail: Callable          # StgCompiler.err
var cls := ""               # the class being checked
var fields := {}            # its fields and its parents': name -> true
var methods := {}           # its methods and its parents'
var scopes := []            # local variables and parameters, the innermost last
var capitals := RegEx.create_from_string(CAPITALS)

# Checks a parsed script. known: classes already read (from packs)
func check(tree: Array, known: Dictionary, p_fail: Callable) -> void:
	fail = p_fail
	var classes := known.duplicate()
	for node in tree:
		if node.n == "class":
			classes[node.name] = node
		elif node.n == "const":
			check_constant(node)
	for node in tree:
		if node.n == "class":
			check_class(node, classes)

func check_class(node: Dictionary, classes: Dictionary) -> void:
	cls = node.name
	fields = {}
	methods = {}
	var c: String = node.name
	var seen := []
	while classes.has(c) and not c in seen:   # its own fields and methods, and its parents'
		seen.append(c)
		for f in classes[c].fields:
			if f.n != "const":
				fields[f.name.get_slice(".", 0)] = true   # a pack's struct fields are already w.count
		for m in classes[c].methods:
			methods[m] = true
		c = classes[c].parent
	for f in node.fields:
		if f.n == "const":
			check_constant(f)
		elif node.settings.has(f.name):
			fail.call(f.line, "%s is a field and a setting of %s: give the field another name" % [f.name, cls])
		if f.name in RELATIVES:
			fail.call(f.line, "%s is a built-in name (This.%s): pick another one" % [f.name, f.name])
	scopes = [{}]
	for f in node.fields:
		check_value(f.get("value"))
	for setting in node.settings.values():
		check_value(setting.value)
	for method in node.methods.values():
		scopes = [{}]
		for p in method.params:
			declare(p.name, method.line)
		check_block(method.body)

func check_constant(node: Dictionary) -> void:
	if capitals.search(node.name) == null:
		fail.call(node.line, "a constant's name is written in capitals: %s" % node.name.to_snake_case().to_upper())

func declare(name: String, line: int) -> void:
	if name in RELATIVES:
		fail.call(line, "%s is a built-in name (This.%s): pick another one" % [name, name])
	scopes[-1][name] = true

func check_block(body: Array) -> void:
	scopes.append({})
	for node in body:
		check_statement(node)
	scopes.pop_back()

func check_statement(node: Dictionary) -> void:
	match node.get("n"):
		"var", "const":
			check_value(node.get("value"))
			if node.n == "const":
				check_constant(node)
			declare(node.name, node.line)
			return
		"for":
			scopes.append({})
			if not node.first.is_empty():
				check_statement(node.first)
			check_value(node.test)
			if not node.step.is_empty():
				check_statement(node.step)
			check_block(node.body)
			scopes.pop_back()
			return
		"each", "options":
			check_value(node.get("over"))
			scopes.append({})
			declare(node.name, node.line)
			check_block(node.body)
			scopes.pop_back()
			return
	check_path(node)
	if is_order(node):
		check_value(node.args[0].value.get("args", []))   # left.start(attack(3)): a method of left
		return
	for key in node:
		if key in BLOCKS:
			check_block(node[key])
		elif key == "cases":
			for c in node.cases:
				check_value(c.values)
				check_block(c.body)
		else:
			check_value(node[key])

# Inside an expression (or a list of them)
func check_value(value: Variant) -> void:
	if value is Array:
		for item in value:
			check_value(item)
	elif value is Dictionary:
		if value.has("n") and (value.has("body") or value.n in ["var", "const", "for", "each", "options"]):
			check_statement(value)
			return
		check_path(value)
		if is_order(value):
			check_value(value.args[0].value.get("args", []))
			return
		for key in value:
			check_value(value[key])

# What a path starts with: a field, a method or a relative written alone
func check_path(node: Dictionary) -> void:
	var path = node.get("path")
	var kind = node.get("n")
	if not path is String or path == "" or not (kind in PATHS or kind in ["call", "hook"]):
		return
	var first: String = path.get_slice(".", 0)
	var line: int = node.get("line", 0)
	if first == "this" and path.get_slice(".", 1) in RELATIVES:
		node.path = path.substr(5)   # This.boss.hp: the compiler's boss.hp
		return
	if is_local(first):
		return
	var called: bool = kind in ["call", "hook"] and not path.contains(".")
	if first in RELATIVES and (path.contains(".") or not called):
		fail.call(line, "%s belongs to the object, like its fields: write This.%s" % [first, path])
	elif fields.has(first) and not called:
		fail.call(line, "%s is a field of %s: write This.%s" % [first, cls, first])
	elif methods.has(first) and not path.contains("."):
		fail.call(line, "%s is a method of %s: write This.%s%s" % [first, cls, first, "(...)" if called else ""])

# left.start(attack(3)): what's started is a method of left
static func is_order(node: Dictionary) -> bool:
	return node.get("n") == "call" and node.path.ends_with(".start") and node.path != "this.start" \
			and node.args.size() == 1 and node.args[0].value is Dictionary

func is_local(name: String) -> bool:
	for s in scopes:
		if s.has(name):
			return true
	return false
