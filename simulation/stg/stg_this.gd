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
#
# It also checks who can use a member written with This, super or alone
# (StgVisibility), and gives the private ones their inner name. Those of
# another object (left.anger) need its type: StgCompiler checks them.
# ---------------------------------------------------------------------------

const RELATIVES := ["boss", "parent", "stage"]           # This.boss: whose the object is
const BLOCKS := ["body", "other"]                        # keys of a node that hold statements
const PATHS := ["name", "assign", "index", "set_item"]   # nodes whose path names a variable
const CAPITALS := "^(\\w+?__)?[A-Z][A-Z0-9_]*$"   # a pack's are Petals__ARMS in here

var fail: Callable          # StgCompiler.err
var cls := ""               # the class being checked
var fields := {}            # its fields and its parents': name -> true
var methods := {}           # its methods and its parents'
var is_team_card := false  # it's one, or its parent is
var scopes := []            # local variables and parameters, the innermost last
var visibility: StgVisibility
var outside := {}           # the constants outside the classes
var capitals := RegEx.create_from_string(CAPITALS)

# Checks a parsed script. known: classes already read (from packs)
# pack_at: the pack a line is in
func check(tree: Array, known: Dictionary, p_fail: Callable, pack_at: Callable) -> void:
	fail = p_fail
	var classes := known.duplicate()
	visibility = StgVisibility.new(classes, pack_at)
	for node in tree:
		if node.n == "class":
			classes[node.name] = node
		elif node.n == "const":
			check_constant(node)
			outside[node.name] = true
		if node.n != "use":
			check_pack(node)
	for node in tree:
		if node.n == "class":
			check_class(node, classes)
	for node in tree:
		if node.n == "class":
			name_private_members(node)

# pack_private needs a pack
func check_pack(member: Dictionary) -> void:
	if StgVisibility.word_of(member) == "pack_private" and visibility.pack_at.call(member.line) == "":
		fail.call(member.line, "pack_private is for the scripts of a pack: this one isn't in a pack")

# The words of a class's own members: the ones the engine calls take none, and
# a method can't be less visible than the one it replaces
func check_words(node: Dictionary) -> void:
	var above := visibility.parents(node.name).slice(1)
	var kind: String = visibility.classes[visibility.parents(node.name)[-1]].parent
	for member in node.fields + node.methods.values():
		check_pack(member)
		var is_method: bool = member.n == "function"
		if is_method and member.visibility != "" and (member.name in StgLibrary.ENGINE_METHODS.get(kind, []) or (kind == "Curve" and member.name == "get_point")):
			fail.call(member.line, "%s is called by the engine: it takes no %s" % [member.name, member.visibility])
			continue
		for c in above:
			var same: Array = visibility.classes[c].methods.values() if is_method else visibility.classes[c].fields
			same = same.filter(func(m): return m.name == member.name and StgVisibility.word_of(m) != "private")
			if same.is_empty():
				continue
			if is_method:
				var problem := StgVisibility.override_problem(member, same[0])
				if problem != "":
					fail.call(member.line, problem)
			elif StgVisibility.word_of(member) == "private":   # the compiler sees the others
				fail.call(member.line, "%s already has a field %s, from %s: pick another name" % [node.name, member.name, c])
			break

# anger -> anger__private_Guardian, for the private members of a class
func name_private_members(node: Dictionary) -> void:
	for f in node.fields:
		if StgVisibility.word_of(f) == "private":
			f.name = StgVisibility.inner_name(f.name, node.name)
	var renamed := {}
	for name in node.methods:
		var m: Dictionary = node.methods[name]
		if StgVisibility.word_of(m) == "private":
			m.name = StgVisibility.inner_name(m.name, node.name)
		renamed[m.name] = m
	node.methods = renamed

func check_class(node: Dictionary, classes: Dictionary) -> void:
	cls = node.name
	fields = {}
	methods = {}
	var c: String = node.name
	var seen := []
	while classes.has(c) and not c in seen:   # its own fields and methods, and its parents'
		seen.append(c)
		for f in classes[c].fields:
			if f.n != "const" and (c == node.name or StgVisibility.word_of(f) != "private"):
				fields[f.name.get_slice(".", 0)] = true   # a pack's struct fields are already w.count
		for m in classes[c].methods:
			if c == node.name or StgVisibility.word_of(classes[c].methods[m]) != "private":
				methods[m] = true
		c = classes[c].parent
	is_team_card = seen.any(func(p): return StgLibrary.TEAM_CARD in classes[p].get("interfaces", []))
	check_words(node)
	for f in node.fields:
		if f.n == "const":
			check_constant(f)
		elif node.settings.has(f.name):
			fail.call(f.line, "%s is a field and a setting of %s: give the field another name" % [f.name, cls])
		if f.name in RELATIVES + ["bosses"]:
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
	if first == "this" and path.get_slice(".", 1).begins_with(StgLibrary.TEAM_BOSS):
		node.path = path.substr(5)
		return
	if first == "this" and path.get_slice(".", 1) == "bosses" and not fields.has("bosses"):
		fail.call(line, "This.bosses is read one boss at a time: This.bosses[0]")
		return
	if first == "this" and path.get_slice(".", 1) == "boss" and is_team_card:
		fail.call(line, "%s is an attack of several bosses: say which one, like This.bosses[0]" % cls)
	if first == "this" and path.get_slice(".", 1) in RELATIVES:
		node.path = path.substr(5)   # This.boss.hp: the compiler's boss.hp
		return
	if first in ["this", "super"]:
		var is_called: bool = kind in ["call", "hook"] and path.get_slice_count(".") == 2
		use_member(node, first + ".", path.get_slice(".", 1), ["methods", "fields"] if is_called or first == "super" else ["fields", "methods"], line)
		return
	if is_local(first):
		return
	if capitals.search(first) != null and not fields.has(first):   # a constant of the class
		use_member(node, "", first, ["fields"], line)
		return
	var called: bool = kind in ["call", "hook"] and not path.contains(".")
	if first in RELATIVES and (path.contains(".") or not called):
		fail.call(line, "%s belongs to the object, like its fields: write This.%s" % [first, path])
	elif fields.has(first) and not called:
		fail.call(line, "%s is a field of %s: write This.%s" % [first, cls, first])
	elif methods.has(first) and not path.contains("."):
		fail.call(line, "%s is a method of %s: write This.%s%s" % [first, cls, first, "(...)" if called else ""])

# Checks that the class being checked can use one of its members (name, after
# `before` in the path), and writes its inner name if it's private.
# tables: where to look first, a field and a method can have the same name
func use_member(node: Dictionary, before: String, name: String, tables: Array, line: int) -> void:
	var from: String = cls if before != "super." else visibility.classes[cls].parent
	var hidden := ""
	for table in tables:
		var found := visibility.find(from, name, table, line)
		if found.is_empty():
			continue
		if found.hidden == "":
			node.path = before + found.name + node.path.substr(before.length() + name.length())
			return
		hidden = hidden if hidden != "" else found.hidden
	if hidden != "" and not (before == "" and outside.has(name)):   # a constant outside has this name too
		fail.call(line, hidden)

# left.start(attack(3)): what's started is a method of left
static func is_order(node: Dictionary) -> bool:
	return node.get("n") == "call" and node.path.ends_with(".start") and node.path != "this.start" \
			and node.args.size() == 1 and node.args[0].value is Dictionary

func is_local(name: String) -> bool:
	for s in scopes:
		if s.has(name):
			return true
	return false
