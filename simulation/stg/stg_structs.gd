extends RefCounted
class_name StgStructs

# ---------------------------------------------------------------------------
# struct Wave { int count; Length speed = 2px; }
#
# The rest of the compiler never sees a struct: this takes the parsed script
# and writes each one as the values it's made of, before anything else:
#   Wave w = Wave(5, 3px);        int w.count = 5; Length w.speed = 3px;
#   w = other;                    w.count = other.count; w.speed = other.speed;
#   Wave[] waves = [Wave(5)...];  int[] waves.count = [5...]; ...
#   for (Wave w in waves)         a loop over the numbers of the lists
#   void send_wave(Wave w)        void send_wave(int w.count, Length w.speed)
# w.count is then a variable like another, with a dot in its name.
# ---------------------------------------------------------------------------

var structs := {}        # name -> its fields: [{ name, type, value ({} = it has to be given) }]
var lists := {}          # names of the lists of structs -> their fields' names (StgCompiler.changed_lists)
var class_vars := {}     # class -> its own fields that are structs: name -> struct, "Wave[]" for a list
var fail: Callable       # StgCompiler.err
var scopes := []         # the variables that are structs, the innermost last: name -> struct, "" = something else

# Rewrites a whole script in place
func expand(tree: Array, p_fail: Callable) -> void:
	fail = p_fail
	for node in tree.duplicate():
		if node.n == "struct":
			tree.erase(node)
			add_struct(node)
	if structs.is_empty():
		return
	scopes = [{}]
	for node in tree.duplicate():   # const Wave[] WAVES: everything can use them
		if node.n in ["const", "var"] and structs.has(node.type):
			var at := tree.find(node)
			tree.remove_at(at)
			for part in declare(node):
				tree.insert(at, part)
				at += 1
	var parents := {}
	for node in tree:
		if node.n == "class":
			parents[node.name] = node.parent
			expand_fields(node)
	for node in tree:
		if node.n == "function":
			expand_method(node)
		elif node.n == "interface":
			for method in node.methods.values():
				expand_method(method)
		elif node.n == "class":
			var kept := scopes.size()
			var line_of := []   # this class and its parents
			var cls: String = node.name
			while class_vars.has(cls) and not cls in line_of:
				line_of.append(cls)
				cls = parents[cls]
			line_of.reverse()
			for c in line_of:
				scopes.append(class_vars[c])
			expand_settings(node)
			for field in node.fields:
				expand_values(field)
			for method in node.methods.values():
				expand_method(method)
			scopes.resize(kept)

# Notes a struct
func add_struct(node: Dictionary) -> void:
	if structs.has(node.name):
		fail.call(node.line, "there are two structs called %s" % node.name)
	structs[node.name] = node.fields

# The fields of a class that are structs become several
func expand_fields(node: Dictionary) -> void:
	var fields := []
	class_vars[node.name] = {}
	scopes.append(class_vars[node.name])
	for field in node.fields:
		fields.append_array(declare(field) if structs.has(field.type) else [field])
	scopes.pop_back()
	node.fields = fields

# wave = Wave(3); in a class that extends the one with the field
func expand_settings(node: Dictionary) -> void:
	for name in node.settings.keys():
		var type := type_of(name)
		if type == "":
			continue
		var given: Dictionary = node.settings[name]
		node.settings.erase(name)
		var parts := list_parts(given.value, type.trim_suffix("[]"), given.line) if type.ends_with("[]") else parts_of(given.value, type, given.line)
		for field in parts:
			node.settings[name + "." + field] = { "value": parts[field], "line": given.line }

# ---------------------------------------------------------------------------
# Code
# ---------------------------------------------------------------------------

func expand_method(method: Dictionary) -> void:
	if structs.has(method.type):
		fail.call(method.line, "a method can't give back a struct: give back one of its values, or keep it in a field")
	scopes.append({})
	var params := []
	for p in method.params:
		if not structs.has(p.type):
			scopes[-1][p.name] = ""
			params.append(p)
			continue
		scopes[-1][p.name] = p.type
		if not p.default.is_empty():
			fail.call(method.line, "%s is a struct: it can't have a default value" % p.name)
		for field in structs[p.type]:
			params.append({ "type": field.type, "name": p.name + "." + field.name, "default": {} })
	method.params = params
	method.body = expand_body(method.body)
	scopes.pop_back()

# The statements of a block
func expand_body(body: Array) -> Array:
	scopes.append({})
	var list := []
	for node in body:
		list.append_array(expand_statement(node))
	scopes.pop_back()
	return list

# One statement: the ones that replace it
func expand_statement(node: Dictionary) -> Array:
	match node.get("n"):
		"var", "const":
			if structs.has(node.type):
				return declare(node)
			expand_values(node)
			scopes[-1][node.name] = ""
			return [node]
		"assign":
			var type := type_of(node.path)
			if type != "":
				if node.op != "=" or type.ends_with("[]"):
					fail.call(node.line, "%s is a struct: give it another one with =, or change one of its values" % node.path)
					return []
				var parts := parts_of(node.value, type, node.line)
				return parts.keys().map(func(f): return { "n": "assign", "path": node.path + "." + f, "op": "=", "value": parts[f], "line": node.line })
		"set_item":
			var type := type_of(node.path)
			if type != "":
				expand_values(node.index)
				var parts := parts_of(node.value, type.trim_suffix("[]"), node.line)
				return parts.keys().map(func(f): return { "n": "set_item", "path": node.path + "." + f, "index": node.index, "op": node.op, "value": parts[f], "line": node.line })
		"call":   # waves.add(Wave(3)), waves.clear()
			var list_name: String = node.path.left(maxi(node.path.rfind("."), 0))
			var type := type_of(list_name)
			if type.ends_with("[]"):
				var method: String = node.path.substr(list_name.length())
				var calls := []
				var parts := parts_of(node.args[0].value, type.trim_suffix("[]"), node.line) if method == ".add" and node.args.size() == 1 else {}
				for field in structs[type.trim_suffix("[]")]:
					var args: Array = node.args if parts.is_empty() else [{ "name": "", "value": parts[field.name] }]
					calls.append({ "n": "call", "path": "%s.%s%s" % [list_name, field.name, method], "args": args, "line": node.line })
				return calls
		"each":
			if structs.has(node.type):
				return [expand_each(node)]
	expand_args(node)
	var loop_scope: bool = node.get("n") in ["for", "each", "options"]
	if loop_scope:
		scopes.append({})
		if node.has("name"):
			scopes[-1][node.name] = ""
	for key in node:
		if key in ["body", "other"]:
			continue
		if key == "cases":
			for c in node.cases:
				expand_values(c.values)
				c.body = expand_body(c.body)
		elif key in ["first", "step"] and not node[key].is_empty():
			node[key] = expand_statement(node[key])[0]
		else:
			expand_values(node[key])
	for key in ["body", "other"]:
		if node.has(key):
			node[key] = expand_body(node[key])
	if loop_scope:
		scopes.pop_back()
	return [node]

# for (Wave w in waves): a loop over their numbers
func expand_each(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var over: String = node.over.get("path", "") if node.over.get("n") == "name" else ""
	if type_of(over) != node.type + "[]":
		fail.call(line, "for (%s %s in ...) goes over a list of them: %s[]" % [node.type, node.name, node.type])
		return { "n": "block", "body": [], "line": line }
	var index := "(%s.number)" % node.name
	var i := { "n": "name", "path": index, "line": line }
	var first: String = structs[node.type][0].name
	var one := { "n": "var", "type": node.type, "list": false, "name": node.name, "line": line,
			"value": { "n": "index", "path": over, "index": i, "member": "", "line": line } }
	return { "n": "for", "line": line,
		"first": { "n": "var", "type": "int", "list": false, "name": index, "value": { "n": "number", "v": 0.0, "unit": "", "t": "0", "line": line }, "line": line },
		"test": { "n": "binary", "op": "<", "a": i, "b": { "n": "name", "path": "%s.%s.length" % [over, first], "line": line }, "line": line },
		"step": { "n": "assign", "path": index, "op": "+=", "value": { "n": "one", "line": line }, "line": line },
		"body": expand_body([one] + node.body) }

# ---------------------------------------------------------------------------
# Values
# ---------------------------------------------------------------------------

# Rewrites what's inside an expression (or a list of them), in place
func expand_values(node: Variant) -> void:
	if node is Array:
		for item in node:
			expand_values(item)
		return
	if not node is Dictionary:
		return
	if node.get("n") == "index" and node.member != "" and type_of(node.path).ends_with("[]"):   # waves[i].count
		node.path += "." + node.member
		node.member = ""
	elif node.get("n") == "name" and node.path.ends_with(".length") and type_of(node.path.trim_suffix(".length")).ends_with("[]"):
		var list: String = node.path.trim_suffix(".length")
		node.path = "%s.%s.length" % [list, structs[type_of(list).trim_suffix("[]")][0].name]
	elif node.get("n") == "name" and node.path.get_slice_count(".") == 2 and structs.has(type_of(node.path.get_slice(".", 0))):   # w.size
		var fields: Array = structs[type_of(node.path.get_slice(".", 0))].map(func(f): return f.name)
		if not node.path.get_slice(".", 1) in fields:
			fail.call(node.get("line", 0), "%s has no %s%s" % [type_of(node.path.get_slice(".", 0)), node.path.get_slice(".", 1), StgCompiler.did_you_mean(node.path.get_slice(".", 1), fields)])
	expand_args(node)
	for key in node:
		if node[key] is Dictionary or node[key] is Array:
			expand_values(node[key])

# A struct given to a method is given as its values: send_wave(w), spawn(Fairy(wave=w))
func expand_args(node: Dictionary) -> void:
	if not node.get("args") is Array:
		return
	var args := []
	for a in node.args:
		var type := struct_of(a.value)
		if type == "":
			args.append(a)
			continue
		var parts := parts_of(a.value, type, node.get("line", 0))
		for field in parts:
			args.append({ "name": a.name if a.name == "" else a.name + "." + field, "value": parts[field] })
	node.args = args

# The struct a value is, "" if it isn't one
func struct_of(value: Dictionary) -> String:
	match value.get("n"):
		"call":
			return value.path if structs.has(value.path) else ""
		"name":
			var type := type_of(value.path)
			return "" if type.ends_with("[]") else type
		"index":
			return type_of(value.path).trim_suffix("[]") if value.member == "" else ""
		"choice":
			return struct_of(value.a)
	return ""

# What a name is here: a struct, "Wave[]" for a list of them, "" for anything else
func type_of(path: String) -> String:
	var name := path.trim_prefix("this.")
	for k in range(scopes.size() - 1, -1, -1):
		if scopes[k].has(name):
			return scopes[k][name]
	return ""

# The values of a struct: field -> expression
func parts_of(value: Dictionary, type: String, line: int) -> Dictionary:
	var parts := {}
	var fields: Array = structs[type]
	if struct_of(value) != type:
		fail.call(line, "a %s is needed here: %s(%s)" % [type, type, ", ".join(fields.map(func(f): return f.name))])
		for field in fields:
			parts[field.name] = { "n": "ecl", "v": { "t": "?", "x": "0", "y": "0", "c": true } }
		return parts
	match value.n:
		"name":
			for field in fields:
				parts[field.name] = { "n": "name", "path": value.path + "." + field.name, "line": line }
		"index":
			if str(value.index).contains("random"):
				fail.call(line, "put the random number in a variable first, then read the list")
			for field in fields:
				parts[field.name] = { "n": "index", "path": value.path + "." + field.name, "index": value.index.duplicate(true), "member": "", "line": line }
		"choice":
			var a := parts_of(value.a, type, line)
			var b := parts_of(value.b, type, line)
			for field in fields:
				parts[field.name] = { "n": "choice", "test": value.test.duplicate(true), "a": a[field.name], "b": b[field.name], "line": line }
		"call":
			var given := {}
			var next := 0
			for a in value.args:
				var name: String = a.name
				if name == "":
					if next >= fields.size():
						fail.call(line, "%s has %d value(s)" % [type, fields.size()])
						break
					name = fields[next].name
					next += 1
				elif not fields.any(func(f): return f.name == name):
					fail.call(line, "%s has no %s%s" % [type, name, StgCompiler.did_you_mean(name, fields.map(func(f): return f.name))])
				given[name] = a.value
			for field in fields:
				if not given.has(field.name) and field.value.is_empty():
					fail.call(line, "%s needs %s" % [type, field.name])
				parts[field.name] = given.get(field.name, field.value if not field.value.is_empty() else { "n": "ecl", "v": { "t": "?", "x": "0", "y": "0", "c": true } })
	for field in parts:
		expand_values(parts[field])
	return parts

# The values of a list of structs: field -> a list
func list_parts(value: Dictionary, type: String, line: int) -> Dictionary:
	var parts := {}
	for field in structs[type]:
		parts[field.name] = { "n": "list", "items": [], "line": line }
	if value.get("n") != "list":
		fail.call(line, "a list needs its values: %s[] ... = [%s(...), %s(...)];" % [type, type, type])
		return parts
	for item in value.items:
		var one := parts_of(item, type, line)
		for field in one:
			parts[field].items.append(one[field])
	return parts

# Wave w = ...; Wave[] waves = [...]; const or not: a declaration for each value
func declare(node: Dictionary) -> Array:
	var type: String = node.type
	var parts := list_parts(node.value, type, node.line) if node.list else parts_of(node.value, type, node.line)
	scopes[-1][node.name] = type + "[]" if node.list else type
	if node.list:
		lists[node.name] = structs[type].map(func(f): return f.name)
	var made := []
	for field in structs[type]:
		var one := { "n": node.n, "type": field.type, "list": node.list, "name": node.name + "." + field.name, "value": parts[field.name], "line": node.line }
		for key in ["visibility", "cls"]:   # a field's: who can use it
			if node.has(key):
				one[key] = node[key]
		made.append(one)
	return made
