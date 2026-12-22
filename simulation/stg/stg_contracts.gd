extends RefCounted
class_name StgContracts

# ---------------------------------------------------------------------------
# What a class has to write, because another one counts on it:
#   abstract class Guardian : Enemy { abstract void attack(); }
#   interface Switchable { void switch_on(Frames time); }
#   class Door : Entity, Switchable { void switch_on(Frames time) { ... } }
#
# This checks that every class writes what's asked for, the way it's asked, and
# that nothing makes an abstract class or an interface. The engine never hears
# of them: StgCompiler starts a method with the number of the enemy's class.
#
# An abstract class can leave out the methods of its interfaces: it gets them
# as abstract methods (add_interface_methods), so the rest only knows those.
# ---------------------------------------------------------------------------

const SEARCHES := ["find_nearest", "find_all", "count_enemies"]   # they take any kind

var compiler: StgCompiler
var interfaces := {}   # name -> its node: { name, interfaces (the ones it extends), methods, line }

func _init(p_compiler: StgCompiler) -> void:
	compiler = p_compiler
	interfaces = compiler.interfaces

# ---------------------------------------------------------------------------
# What a class is
# ---------------------------------------------------------------------------

# Everything a class (or an interface) is: itself, the classes it extends, and
# all their interfaces
static func kinds_of(cls: String, classes: Dictionary, p_interfaces: Dictionary) -> Array:
	var list := []
	while classes.has(cls) and not cls in list:
		list.append(cls)
		cls = classes[cls].parent
	var left := []
	for c in list:
		left.append_array(classes[c].get("interfaces", []))
	if p_interfaces.has(cls):
		left.append(cls)
	while not left.is_empty():
		var name: String = left.pop_front()
		if p_interfaces.has(name) and not name in list:
			list.append(name)
			left.append_array(p_interfaces[name].interfaces)
	return list

# The methods some interfaces ask for: [{ from (the interface), method }]
static func asked_methods(names: Array, p_interfaces: Dictionary) -> Array:
	var list := []
	for name in names:
		if p_interfaces.has(name):
			for m in p_interfaces[name].methods.values():
				list.append({ "from": name, "method": m })
	return list

# The interfaces a class names itself, with the ones they extend
func own_interfaces(node: Dictionary) -> Array:
	var list := []
	for name in node.get("interfaces", []):
		for kind in kinds_of(name, {}, interfaces):
			if not kind in list:
				list.append(kind)
	return list

# The interfaces a script declares, and the language's
static func interfaces_in(tree: Array) -> Dictionary:
	var list := { StgLibrary.TEAM_CARD: { "n": "interface", "name": StgLibrary.TEAM_CARD, "interfaces": [], "methods": {}, "line": 0 } }
	for node in tree:
		if node.n == "interface":
			list[node.name] = node
	return list

# ---------------------------------------------------------------------------
# Reading
# ---------------------------------------------------------------------------

# Notes the interfaces of a script
func read(tree: Array) -> void:
	interfaces = interfaces_in(tree)
	compiler.interfaces = interfaces
	var seen := {}
	for node in tree:
		if node.n in ["class", "enum", "struct", "interface"]:
			if seen.has(node.name) and "interface" in [node.n, seen[node.name]]:
				compiler.err(node.line, "%s is already %s: pick another name" % [node.name, "an " + seen[node.name] if seen[node.name] in ["interface", "enum"] else "a " + seen[node.name]])
			seen[node.name] = node.n
		if node.n == "interface" and StgCompiler.is_taken(node.name):
			compiler.err(node.line, "%s is a built-in name: pick another one" % node.name)

# Gives the abstract classes the methods of their interfaces that they don't
# write. Before the structs are taken apart: these copies are too
func add_interface_methods(tree: Array) -> void:
	var classes := {}
	for node in tree:
		if node.n == "class":
			classes[node.name] = node
	for node in classes.values():
		if not node.get("is_abstract", false):
			continue
		for asked in asked_methods(own_interfaces(node), interfaces):
			var name: String = asked.method.name
			if not kinds_of(node.name, classes, {}).any(func(c): return classes[c].methods.has(name)):
				node.methods[name] = asked.method.duplicate(true)

# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------

# Checks a whole script, once its classes are known
func check(tree: Array) -> void:
	for node in interfaces.values():
		check_names(node)
		check_conflicts(node.name, [node.name] + own_interfaces(node), node.line)
		for m in node.methods.values():
			if m.name == "main" or m.name.begins_with("on_"):
				compiler.err(m.line, "%s is called by the engine: an interface can't ask for it" % m.name)
			compiler.check_method(m)
	for node in tree:
		if node.n == "class":
			check_names(node)
			check_class(node)
			check_uses(node, node.name)
		elif node.n == "function":
			check_uses(node, "")

# class Door : Entity, Switchable: what's after the parent
func check_names(node: Dictionary) -> void:
	var seen := []
	for name in node.interfaces:
		if name in seen:
			compiler.err(node.line, "%s has %s twice" % [node.name, name])
		elif not interfaces.has(name):
			if compiler.classes.has(name) or StgLibrary.CLASSES.has(name):
				compiler.err(node.line, "%s is a class, not an interface: %s" % [name, "a class only extends one" if node.n == "class" else "an interface only extends interfaces"])
			else:
				compiler.err(node.line, "unknown interface %s%s" % [name, StgCompiler.did_you_mean(name, interfaces.keys())])
		elif node.n == "interface" and node.name in kinds_of(name, {}, interfaces):
			compiler.err(node.line, "%s extends itself" % node.name)
		seen.append(name)
	if StgLibrary.TEAM_CARD in node.interfaces and (node.n != "class" or not node.kind in StgLibrary.ATTACKS):
		compiler.err(node.line, "TeamCard is for the attacks of a boss: class %s : SpellCard, TeamCard" % node.name)
	elif node.n == "class" and node.interfaces.any(func(i): return i != StgLibrary.TEAM_CARD) and not node.kind in StgLibrary.ENEMY_KINDS:
		compiler.err(node.line, "a %s can't have an interface: only what a script can start a method of (Enemy, Boss, Entity, Item)" % node.kind)

# Two interfaces that ask for one method in two ways
func check_conflicts(name: String, kinds: Array, line: int) -> Array:
	var first := {}
	var clashes := []
	for asked in asked_methods(kinds, interfaces):
		var m: Dictionary = asked.method
		if not first.has(m.name):
			first[m.name] = asked
		elif not is_same_method(m, first[m.name].method) and not m.name in clashes:
			clashes.append(m.name)
			compiler.err(line, "%s can't be both %s and %s: one asks for %s, the other for %s" % [name, first[m.name].from, asked.from, first[m.name].method.said, m.said])
	return clashes

# A class writes what its interfaces and its abstract parents ask for
func check_class(node: Dictionary) -> void:
	var cls: String = node.name
	var classes := compiler.classes
	var above := compiler.parents(cls).slice(1)
	var done := check_conflicts(cls, own_interfaces(node), node.line)   # methods with a mistake already
	var asked := asked_methods(kinds_of(cls, classes, interfaces), interfaces)
	for c in above:
		for m in classes[c].methods.values():
			if m.get("is_abstract", false):
				asked.append({ "from": c, "method": m })
	for a in asked:   # written another way
		var m: Dictionary = a.method
		if m.name in done:
			continue
		var found := find_method(cls, m.name)
		# (inherited: it's been checked in the parent, unless the interface is new)
		if found.is_empty() or (found[0] != cls and not a.from in own_interfaces(node)):
			continue
		if not is_same_method(found[1], m):
			done.append(m.name)
			compiler.err(found[1].line, "%s asks for %s%s: %s has %s" % [a.from, m.said, where(m, found[1].line), cls, found[1].said])
		elif interfaces.has(a.from) and StgVisibility.word_of(found[1]) != "public":
			done.append(m.name)
			compiler.err(found[1].line, "%s is %s: %s asks for it, so everyone can use it" % [m.name, StgVisibility.word_of(found[1]), a.from])
	if node.get("is_abstract", false):
		return
	for m in node.methods.values():
		if m.get("is_abstract", false):
			done.append(m.name)
			compiler.err(m.line, "%s is abstract, so its class is too: abstract class %s" % [m.name, cls])
	for a in asked:   # not written
		var m: Dictionary = a.method
		var found := find_method(cls, m.name)
		if m.name in done or (not found.is_empty() and not found[1].get("is_abstract", false)):
			continue
		if above.any(func(c): return not classes[c].get("is_abstract", false) and a.from in kinds_of(c, classes, interfaces)):
			continue   # said for the parent
		done.append(m.name)
		if compiler.parents(cls).any(func(c): return classes[c].methods.has(StgVisibility.inner_name(m.name, c))):
			compiler.err(node.line, "%s is private in %s: %s asks for it, so it can't be" % [m.name, cls, a.from])
		else:
			compiler.err(node.line, "%s has to write %s: %s asks for it%s" % [cls, m.said, a.from, where(m, node.line)])

# A method of a class or of its parents: [the class it's in, the method]
func find_method(cls: String, name: String) -> Array:
	var found := compiler.find_method(cls, name)
	return found if not found.is_empty() and found[0] != "" else []

# Test for two methods called the same way (their parameters' names don't count)
static func is_same_method(a: Dictionary, b: Dictionary) -> bool:
	return a.type == b.type and a.params.map(func(p): return p.type) == b.params.map(func(p): return p.type)

# " (line 3)", or " (guards.ir5f, line 3)" from another file
func where(m: Dictionary, from: int) -> String:
	@warning_ignore("integer_division")
	var file: int = m.line / StgCompiler.LINES_PER_FILE
	@warning_ignore("integer_division")
	var is_here := file == from / StgCompiler.LINES_PER_FILE
	return " (%sline %d)" % ["" if is_here else compiler.files[file].get_file() + ", ", m.line % StgCompiler.LINES_PER_FILE]

# Finds what makes, fires or runs an abstract class or an interface, and what
# calls an abstract method with super. cls: the class this is in
func check_uses(value: Variant, cls: String) -> void:
	if value is Array:
		for item in value:
			check_uses(item, cls)
		return
	if not value is Dictionary:
		return
	if value.get("name") is String and value.name == "touch_class":   # an argument: a class and the ones that extend it
		return
	if value.get("path") is String:
		check_path(value, cls)
		if value.path in SEARCHES and value.get("args") is Array:
			check_uses(value.args.slice(1), cls)
			return
	for key in value:
		if not (key is String and key == "touch_class"):
			check_uses(value[key], cls)

func check_path(node: Dictionary, cls: String) -> void:
	var first: String = node.path.get_slice(".", 0)
	var line: int = node.get("line", 0)
	if interfaces.has(first):
		compiler.err(line, "%s is an interface: here it takes a class that has it%s" % [first, examples(first)])
	elif compiler.classes.has(first) and compiler.classes[first].get("is_abstract", false) and node.path.get_slice(".", 1) != "all":
		compiler.err(line, "%s is abstract: here it takes a class that extends it%s" % [first, examples(first)])
	elif first == "super" and cls != "":
		var name: String = node.path.get_slice(".", 1)
		var found := find_method(compiler.classes[cls].parent, name)
		if not found.is_empty() and found[1].get("is_abstract", false):
			compiler.err(line, "%s has no code in %s: it's abstract there" % [name, found[0]])

# ", like Door or Lamp": the classes that can be used in its place
func examples(kind: String) -> String:
	var list := compiler.classes.keys().filter(func(c): return not compiler.classes[c].get("is_abstract", false) and kind in compiler.kinds_of(c))
	return "" if list.is_empty() else ", like " + " or ".join(list.slice(0, 2))
