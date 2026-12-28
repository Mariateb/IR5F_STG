extends RefCounted
class_name StgExpressions

# ---------------------------------------------------------------------------
# Works out the type and the ECL text of expressions, and the lists (a part of
# StgCompiler, which says what a value is).
# ---------------------------------------------------------------------------

var compiler: StgCompiler:   # weakly: it holds this part
	get:
		return compiler_ref.get_ref()
var compiler_ref: WeakRef

func _init(p_compiler: StgCompiler) -> void:
	compiler_ref = weakref(p_compiler)

# ---------------------------------------------------------------------------
# Expressions
# ---------------------------------------------------------------------------

# The value of an expression where a type is wanted: an enemy is also the
# point where it is
func eval_as(type: String, node: Dictionary) -> Dictionary:
	var v := eval(node)
	if type == "Text":
		return as_text_number(v)
	return place_of(v) if type == "Point" else v

# A text as a number, to keep it in a variable: the same one in every script.
# TXT tells the engine which text it is
func as_text_number(v: Dictionary) -> Dictionary:
	if v.t != "text":
		return v
	var number: int = v.x.hash() & 0x3FFFFFFF
	if compiler.texts.get(number, v.x) != v.x:
		return compiler.bad(1, "\"%s\" and \"%s\" can't both be kept in variables: change a letter" % [v.x, compiler.texts[number]])
	compiler.texts[number] = v.x
	return { "t": "Text", "x": str(number), "c": true }

# A text for an instruction: as it is, or the variable it's read from
func text_in_ecl(v: Dictionary, line: int) -> String:
	if v.t != "Text":
		return v.x
	var kept: String = v.x
	if not kept.begins_with("$") or not kept.substr(1).is_valid_int():
		kept = compiler.new_temp(line)
		compiler.emit("%s = %s" % [kept, v.x], line)
	return "{%s}" % kept

# Where an enemy kept in a variable is, as a point (other values: unchanged)
func place_of(v: Dictionary) -> Dictionary:
	return { "t": "Point", "x": "enemy_x(%s)" % v.x, "y": "enemy_y(%s)" % v.x, "c": false } if StgCompiler.is_enemy(v.t) else v

# The value of an expression
func eval(node: Dictionary) -> Dictionary:
	if compiler.is_hidden_in_boss(node):
		return compiler.bad()
	match node.n:
		"ecl": return node.v   # already a value (on_hp(50%))
		"number": return eval_number(node)
		"text":
			if node.t.strip_edges() == "" or node.t.contains("#"):
				return compiler.bad(node.line, "a text can't be empty or contain #")
			return { "t": "text", "x": node.t.strip_edges(), "c": true }
		"name": return eval_name(node)
		"call": return eval_call(node)
		"group": return { "t": "Group", "x": "%s@%d" % [node.name, node.line], "c": true }
		"point":
			var a := eval(node.a)
			var b := eval(node.b)
			compiler.need("Length", a, node.line, "the x of a point")
			compiler.need("Length", b, node.line, "the y of a point")
			return { "t": "Point", "x": a.x, "y": b.x, "c": a.c and b.c }
		"unary":
			var v := eval(node.a)
			if node.op == "!":
				compiler.need("int", v, node.line, "!")
				return { "t": "int", "x": negate(v), "c": v.c }
			if v.t == "?":
				return v
			if not v.t in StgLibrary.VALUE_TYPES and v.t != "Point":
				return compiler.bad(node.line, "a %s can't be negative" % v.t)
			var minus := { "t": v.t, "x": minus_text(v.x), "c": v.c }
			if v.t == "Point":
				minus["y"] = minus_text(v.y)
			return minus
		"binary":
			if node.op in ["&&", "||"]:
				return eval_logic(node)
			return binary(node.op, eval(node.a), eval(node.b), node.line)
		"is": return eval_is(node)
		"choice": return eval_choice(node)
		"index": return eval_index(node)
		"list": return compiler.bad(node.line, "a list has to be declared first: Color[] rainbow = [Color.RED, Color.ORANGE];")
	return compiler.bad(node.get("line", 0), "this can't be used as a value")

# Takes back what was written after out had `size` lines
func unwrite(size: int) -> void:
	compiler.out.resize(size)
	compiler.ecl_lines.resize(size)

# Test for a value that divides by something that can be 0
static var divisions := RegEx.create_from_string("[/%] [^0-9]")
static func can_divide_by_zero(v: Dictionary) -> bool:
	return divisions.search(str(v.get("x", ""), "|", v.get("y", ""))) != null

# a && b, a || b. When b calls a method or divides, it's only done if a leaves
# a doubt: n != 0 && 10 / n > 1
func eval_logic(node: Dictionary) -> Dictionary:
	var a := eval(node.a)
	var size := compiler.out.size()
	compiler.scope = { "names": known_kinds(node.a) if node.op == "&&" else {}, "up": compiler.scope }   # left is Door && left.is_open
	var b := eval(node.b)
	compiler.scope = compiler.scope.up
	var v := binary(node.op, a, b, node.line)
	if (compiler.out.size() == size and not can_divide_by_zero(b)) or v.t == "?":
		return v
	unwrite(size)
	var done := compiler.new_label("known")
	var result := compiler.new_temp(node.line)
	compiler.emit("%s = (%s != 0)" % [result, a.x], node.line)
	compiler.emit("JMP %s (%s %s 0)" % [done, result, "==" if node.op == "&&" else "!="], node.line)
	compiler.scope = { "names": known_kinds(node.a) if node.op == "&&" else {}, "up": compiler.scope }
	compiler.emit("%s = (%s != 0)" % [result, eval(node.b).x], node.line)
	compiler.scope = compiler.scope.up
	compiler.emit(done + ":", node.line)
	return { "t": "int", "x": result, "c": false }

# left is Door: its class is one of those. False once it's gone, and for null
func eval_is(node: Dictionary) -> Dictionary:
	var who := eval(node.a)
	if who.t == "?" or who.t == "null":
		return who if who.t == "?" else compiler.bad(node.line, "null is nothing: compare with == null")
	if not StgCompiler.is_enemy(who.t):
		return compiler.bad(node.line, "is tells what an enemy or an entity is, not %s" % StgCompiler.wanted_text(who.t).get_slice(",", 0))
	if tested_type(node.cls) == "":
		return compiler.bad(node.line, "is needs a class that extends Enemy, Entity, Item or Boss, or an interface%s" % StgCompiler.did_you_mean(node.cls, compiler.classes.keys() + compiler.interfaces.keys()))
	var kinds := { "Entity": StgLibrary.ENEMY_KINDS, "Enemy": ["Enemy", "Boss"], "BossTeam": ["BossTeam"], "Item": ["Item"], "Boss": ["Boss"] }
	var tests := PackedStringArray()
	for c in compiler.classes:
		if not compiler.is_abstract(c) and compiler.classes[c].kind in StgLibrary.ENEMY_KINDS and (compiler.classes[c].kind in kinds.get(node.cls, []) or node.cls in compiler.kinds_of(c)):
			tests.append("enemy_class(%s) == %d" % [who.x, compiler.class_number(c)])
	return { "t": "int", "x": "0" if tests.is_empty() else "((%s))" % ") || (".join(tests), "c": false }

# The type of something that's a Door, "" if nothing can be one
func tested_type(cls: String) -> String:
	if cls in StgLibrary.ENEMY_KINDS or compiler.interfaces.has(cls) or (compiler.classes.has(cls) and compiler.classes[cls].kind in StgLibrary.ENEMY_KINDS):
		return compiler.var_type(cls, 0)
	return ""

# What a condition says of the variables of this method, where it's true:
# after left is Door, left is a Door. body: the code it's for; a variable that
# changes in it stays what it was
func known_kinds(test: Dictionary, body := []) -> Dictionary:
	if test.get("n") == "binary" and test.op == "&&":
		return known_kinds(test.a, body).merged(known_kinds(test.b, body), true)
	if test.get("n") != "is" or test.a.get("n") != "name" or compiler.side != StgCompiler.Side.ENEMY:
		return {}
	var entry := compiler.find_name(test.a.path)
	var type := tested_type(test.cls)
	if entry.get("k") != "var" or entry.routine != compiler.routine or type == "" or not StgCompiler.is_enemy(entry.type) \
			or compiler.fits(type, { "t": entry.type }) or changes(body, test.a.path):
		return {}
	return { test.a.path: entry.merged({ "type": type, "is_known": true }, true) }

# Test for code that gives a variable another value
static func changes(code: Variant, path: String) -> bool:
	if code is Array:
		return code.any(func(c): return changes(c, path))
	if not code is Dictionary:
		return false
	return (code.get("n") == "assign" and code.path == path) or code.values().any(func(c): return changes(c, path))

# test ? a : b. When a or b calls a method or divides, only the chosen one does
func eval_choice(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var test := condition(node.test)
	var size := compiler.out.size()
	var a := eval(node.a)
	var b := eval(node.b)
	var v := choose(test, a, b, line)
	if (compiler.out.size() == size and not can_divide_by_zero(a) and not can_divide_by_zero(b)) or v.t == "?":
		return v
	unwrite(size)
	var other := compiler.new_label("else")
	var done := compiler.new_label("endif")
	var result := { "t": v.t, "x": compiler.new_temp(line), "c": false }
	if v.t == "Point":
		result["y"] = compiler.new_temp(line)
	compiler.emit("JMP %s %s" % [other, negate(test)], line)
	for part in [node.a, node.b]:
		v = eval_as(result.t, part)
		compiler.emit("%s = %s" % [result.x, v.x], line)
		if result.has("y"):
			compiler.emit("%s = %s" % [result.y, v.get("y", "0")], line)
		if part == node.a:
			compiler.emit("JMP " + done, line)
			compiler.emit(other + ":", line)
	compiler.emit(done + ":", line)
	compiler.style_now = ""
	return result

# rainbow[i]: past the end, the list starts over
func eval_index(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var list := compiler.find_name(node.path.trim_prefix("this."))
	if list.get("k") == "array":
		return eval_array_item(list, node)
	if list.get("k") != "list":
		return compiler.bad(line, "%s isn't a list%s" % [node.path, StgCompiler.did_you_mean(node.path, compiler.names_in_scope()) if list.is_empty() else ""])
	var index := eval(node.index)
	compiler.need("int", index, line, "the number of a value of " + node.path)
	var v: Dictionary
	if index.x.is_valid_int():
		v = list.items[posmod(index.x.to_int(), list.items.size())]
	else:
		v = { "t": list.type, "c": index.c, "x": "item(%s, %s)" % [index.x, ", ".join(list.items.map(func(i): return i.x))] }
		if list.type == "Point":
			if is_random(index.x) and node.member == "":   # it would be rolled twice, once for x and once for y
				return compiler.bad(line, "put the random number in a variable first, then read the list")
			v["y"] = "item(%s, %s)" % [index.x, ", ".join(list.items.map(func(i): return i.y))]
	if node.member == "":
		return v
	if v.t != "Point" or not node.member in ["x", "y"]:
		return compiler.bad(line, "a value of %s has no .%s" % [node.path, node.member])
	return { "t": "Length", "x": v[node.member], "c": v.c }

# Test for an ECL text that changes each time it's read
static func is_random(x: String) -> bool:
	return x.contains("rand(") or x.contains("$RANG")

# 2px, 90deg, 30f, 1.5s, 2x, 12
func eval_number(node: Dictionary) -> Dictionary:
	var v: float = node.v
	var type := "int"
	var value := int(v)
	match node.unit:
		"px":
			type = "Length"
			value = roundi(v * GameBoard.UNIT)
		"deg":
			type = "Angle"   # rounded down, like deg() in ECL
			value = floori(v * GameBoard.ANGLE_UNIT / 360.0 + 0.000001)
		"f":
			type = "Frames"
			if v != floorf(v):
				return compiler.bad(node.line, "%s: there are no parts of a frame" % node.t)
		"s":
			type = "Frames"
			value = roundi(v * 60.0)
		"x":
			type = "Scale"
			value = roundi(v * 256.0)
		"beat", "beats":
			return { "t": "Frames", "x": "beat_time(%d)" % roundi(v * 256.0), "c": false }
		"%":
			return compiler.bad(node.line, "a percentage only goes in on_hp(50%)")
		_:
			if v != floorf(v):
				return compiler.bad(node.line, "%s needs a unit (px, deg, s, x): plain numbers are whole" % node.t)
	var number := { "t": type, "x": str(value), "c": true }
	if type == "int" and value == 0:
		number["zero"] = true
	return number

# A variable, constant or built-in value
func eval_name(node: Dictionary) -> Dictionary:
	var name: String = node.path
	if name.begins_with(StgLibrary.TEAM_BOSS) and not name.contains("."):
		return compiler.attack_writer.team_boss(name, node.line)
	var entry := compiler.find_name(name)
	if not entry.is_empty():
		match entry.k:
			"value":
				return entry.v
			"option":
				return { "t": "place", "base": "$%d" % compiler.find_name(name + ".index").slot, "x": "0", "y": "0", "c": false }
			"other":
				return { "t": "Point", "x": "other_bullet(0)", "y": "other_bullet(1)", "c": false }
			"list", "array":
				return compiler.bad(node.line, "%s is a list: take one of its values, like %s[0]" % [name, name])
		if entry.routine != -1 and entry.routine != compiler.routine:
			return compiler.bad(node.line, compiler.other_routine_message(name))
		if entry.k == "Point":
			return { "t": "Point", "x": "$%d" % entry.x, "y": "$%d" % entry.y, "c": false }
		return { "t": entry.type, "x": "$%d" % entry.slot, "c": false }
	if compiler.side != StgCompiler.Side.ENEMY and name == "Player":
		return { "t": "place", "base": "", "x": "0", "y": "0", "c": true }
	if name.ends_with(".x") or name.ends_with(".y"):   # of a const point
		entry = compiler.find_name(name.left(-2))
		if entry.get("k") == "value" and entry.v.t == "Point":
			return { "t": "Length", "x": entry.v[name.right(1)], "c": true }
	if name.ends_with(".length"):
		entry = compiler.find_name(name.trim_suffix(".length").trim_prefix("this."))
		if entry.get("k") == "array":
			if not can_use(entry, name, node.line):
				return compiler.bad()
			return { "t": "int", "c": false, "x": "list_size(%d)" % entry.number if entry.holds == 0 else "list_alive(%d, %d)" % [entry.number, entry.holds] }
		if entry.get("k") == "list":
			return { "t": "int", "x": str(entry.items.size()), "c": true }
	var bullet := compiler.bullet_before_dot(name)
	if bullet.get("which", 0) == 1:
		return compiler.other_value(bullet, node.line)
	var other := enemy_before_dot(name, node.line)
	var task := task_before_dot(name)
	if not task.is_empty():
		if name.ends_with(".is_running"):
			return { "t": "int", "x": "task_running(%s)" % task.x, "c": false }
		return compiler.bad(node.line, "a Task has is_running and stop()")
	var laser := laser_before_dot(name)
	if not laser.is_empty():
		return laser_value(laser, node.line)
	if not other.is_empty():
		return enemy_value(other, name.get_slice(".", name.get_slice_count(".") - 1), node.line)
	var rule := compiler.value_rule(name)
	if not rule.is_empty():
		var value := library_value(rule, name in ["true", "false", "null"])
		if name == "this.hp" and compiler.unit.has("bottom"):
			value.x = join("-", value.x, compiler.unit.bottom)   # in an attack: its own HP
		return value
	if compiler.classes.has(name):
		if compiler.classes[name].kind == "Bullet":
			compiler.touched[name] = node.line
			return { "t": "class", "x": str(compiler.groups.get(name, 0)), "c": true }
		return compiler.bad(node.line, "%s is a class: it can't be used as a value%s" % [name, ", but %s() is a curve" % name if compiler.classes[name].kind == "Curve" else ""])
	var prefix := name.get_slice(".", 0)
	var constant := name.substr(prefix.length() + 1)
	if prefix == "Sprite" and compiler.side != StgCompiler.Side.ENEMY:
		if not compiler.sprites.is_empty() and not constant in compiler.sprites:
			return compiler.bad(node.line, "the character has no sprite %s%s (it has %s)" % [constant, StgCompiler.did_you_mean(constant, compiler.sprites), ", ".join(compiler.sprites)])
		return { "t": "Sprite", "x": constant, "c": true }
	if StgLibrary.NAMES.has(prefix) and name.contains("."):
		rule = StgLibrary.NAMES[prefix]
		var known := StgCompiler.names_of(prefix)
		if not constant in known:
			var hint := StgCompiler.did_you_mean(constant, known)
			if known.is_empty():
				hint = ": add it in assets/assets.json"
			return compiler.bad(node.line, "%s has no %s%s" % [prefix, constant, hint if hint != "" else " (it has %s)" % ", ".join(known)])
		var ecl: String = rule[1].get(constant, constant)
		# ECL knows its own names; the others are numbers
		var value := ecl if rule[0] in ECLNames.NAME_TABLES else str(rule[0][ecl])
		return { "t": rule[2] if rule.size() > 2 else prefix, "x": value, "c": true }
	if compiler.enums.has(prefix):
		var values: Array = compiler.enums[prefix].values
		if not constant in values:
			if constant == "":
				return compiler.bad(node.line, "%s is an enum: use one of its values, like %s.%s" % [prefix, prefix, values[0]])
			var hint := StgCompiler.did_you_mean(constant, values)
			return compiler.bad(node.line, "%s has no %s%s" % [prefix, constant, hint if hint != "" else " (it has %s)" % ", ".join(values)])
		return { "t": prefix, "x": str(values.find(constant)), "c": true }
	if StgLibrary.VALUES.has(name) or StgLibrary.BULLET_VALUES.has(name):
		return compiler.bad(node.line, "%s %s" % [name, "doesn't exist for a bullet" if compiler.in_event else ("only exists in a bullet's on_burst" if compiler.side == StgCompiler.Side.ENEMY else "can't be read by a shot or a bomb")])
	if StgLibrary.PLAYER_VALUES.has(name):
		return compiler.bad(node.line, "%s is for shot types and bombs" % name)
	if not compiler.call_writer.called_method(name).is_empty():
		return compiler.bad(node.line, "%s is a method: call it with %s(...), or run it at the same time with start(%s)" % [name, name, name])
	for table in compiler.enums:
		if name in compiler.enums[table].values:
			return compiler.bad(node.line, "unknown name %s - did you mean %s.%s?" % [name, table, name])
	for table in StgLibrary.NAMES:
		if name in StgCompiler.names_of(table):
			return compiler.bad(node.line, "unknown name %s - did you mean %s.%s?" % [name, table, name])
	return compiler.bad(node.line, "unknown name %s%s" % [name, StgCompiler.did_you_mean(name, compiler.names_in_scope() + StgLibrary.VALUES.keys())])

# The Task kept in a variable before the dot: spiral in spiral.stop. {} if none
func task_before_dot(path: String) -> Dictionary:
	var entry := compiler.find_name(path.left(maxi(path.rfind("."), 0)))
	if entry.get("k") != "var" or entry.type != "Task" or (entry.routine != -1 and entry.routine != compiler.routine):
		return {}
	return { "t": "Task", "x": "$%d" % entry.slot, "c": false }

# The Laser kept in a variable before the dot, and what comes after it
# (member): beam in beam.turn, beam.tip.x. {} if none
func laser_before_dot(path: String) -> Dictionary:
	var dot := path.rfind(".")
	if path.ends_with(".tip.x") or path.ends_with(".tip.y"):
		dot = path.length() - 6
	var entry := compiler.find_name(path.left(maxi(dot, 0)))
	if entry.get("k") != "var" or entry.type != "Laser" or (entry.routine != -1 and entry.routine != compiler.routine):
		return {}
	return { "x": "$%d" % entry.slot, "member": path.substr(dot + 1) }

# The Laser, Plane or Decoration kept in a variable before the dot, and what comes after it. {} if none
func handle_before_dot(path: String) -> Dictionary:
	var dot := path.rfind(".")
	var entry := compiler.find_name(path.left(maxi(dot, 0)))
	if entry.get("k") != "var" or not StgLibrary.HANDLE_METHODS.has(entry.type) or (entry.routine != -1 and entry.routine != compiler.routine):
		return {}
	return { "x": "$%d" % entry.slot, "member": path.substr(dot + 1), "type": entry.type }

# beam.angle, beam.tip
func laser_value(laser: Dictionary, line: int) -> Dictionary:
	var name: String = laser.member.get_slice(".", 0)
	if not StgLibrary.LASER_VALUES.has(name):
		return compiler.bad(line, "a Laser has no .%s%s (it has: %s)" % [name, StgCompiler.did_you_mean(name, StgLibrary.LASER_VALUES.keys()), ", ".join(StgLibrary.LASER_VALUES.keys())])
	var rule: Array = StgLibrary.LASER_VALUES[name]
	var v := { "t": rule[0], "x": rule[1].format({ "laser": laser.x }), "c": false }
	if laser.member.ends_with(".y"):
		v.x = rule[2].format({ "laser": laser.x })
	if laser.member.contains("."):
		v.t = "Length"
	elif rule[0] == "Point":
		v["y"] = rule[2].format({ "laser": laser.x })
	return v

# The enemy kept in a variable that a path starts with: left in left.hp,
# this.left in this.left.move_to, left.friend in left.friend.x. {} if none
func enemy_before_dot(path: String, line: int) -> Dictionary:
	var dot := path.rfind(".")
	if dot == -1 or compiler.side != StgCompiler.Side.ENEMY:
		return {}
	var before := path.left(dot)
	if before.begins_with(StgLibrary.TEAM_BOSS) and not before.contains("."):
		return compiler.attack_writer.team_boss(before, line)
	var entry := compiler.find_name(before)
	if entry.get("k") == "var" and StgCompiler.is_enemy(entry.type):
		return eval_name({ "path": before, "line": line })
	if before == "stage" and entry.is_empty():
		return the_stage(path.substr(dot + 1), line)
	var other := enemy_before_dot(before, line)
	if other.is_empty() or other.t == "?":
		return other
	var v := enemy_value(other, before.get_slice(".", before.get_slice_count(".") - 1), line)
	return v if StgCompiler.is_enemy(v.t) else {}

# The stage being played, like an enemy kept in a variable: its fields are
# shared by everyone (stage.keys_found). With several stages, the one that has
# this field
func the_stage(member: String, line: int) -> Dictionary:
	var cls := compiler.main_class(["Stage"])
	var slot := -1
	for c in compiler.classes:
		if compiler.classes[c].kind != "Stage":
			continue
		var name: String = compiler.visibility.find(c, member, "fields", line).get("name", "")
		for f in compiler.unit_of(c).fields:
			if f.name != name:
				continue
			if slot != -1 and f.slot != slot:
				return compiler.bad(line, "several stages have a field %s: put it in one class that they all extend" % member)
			if slot == -1:
				slot = f.slot
				cls = c
	if cls == "":
		compiler.err(line, "there's no stage in this script: This.stage.something is a field of its class that extends Stage")
		return { "t": "?", "x": "0", "c": false }
	return { "t": "Enemy:" + cls, "x": "$STAGE", "c": false }

# A field of an enemy kept in a variable: { type, slot }, {} if there's none
# that this line can use
func enemy_field(other: Dictionary, name: String, line: int) -> Dictionary:
	if other.t.contains(":"):
		var cls: String = other.t.get_slice(":", 1)
		var member := compiler.visibility.find(cls, name, "fields", line)
		if member.get("hidden", "") != "":
			return {}
		for f in compiler.unit_of(cls).fields:
			if f.name == member.get("name"):
				return f
	return {}

# Why this line can't use a member of an enemy kept in a variable, "" if it
# can or if there's none
func hidden_member(other: Dictionary, name: String, line: int) -> String:
	if not other.t.contains(":"):
		return ""
	return compiler.visibility.find(other.t.get_slice(":", 1), name, "fields", line).get("hidden", "")

# The fields of a class that this line can give: Guardian(anger=3), by the
# name the script says
func given_fields(cls: String, line: int) -> Dictionary:
	var list := {}
	for f in compiler.class_fields(cls):
		if compiler.visibility.refusal(f, line) == "":
			list[StgVisibility.plain_name(f.name)] = f
	return list

# The arguments of Guardian(anger=3), without the fields this line can't use
func open_args(cls: String, args: Array, line: int) -> Array:
	return args.filter(func(a):
		var why: String = compiler.visibility.find(cls, a.name.get_slice(".", 0), "fields", line).get("hidden", "") if a.name != "" else ""
		if why != "":
			compiler.err(line, why)
		return why == "")

# What can be read from it: left.hp, and its class's fields
func enemy_value(other: Dictionary, name: String, line: int) -> Dictionary:
	if other.t == "?":
		return compiler.bad()
	var field := enemy_field(other, name, line)
	if not field.is_empty():
		return { "t": field.type, "x": "enemy_var(%s, %d)" % [other.x, field.slot], "c": false }
	if StgLibrary.ENEMY_VALUES.has(name):
		var rule: Array = StgLibrary.ENEMY_VALUES[name]
		return { "t": rule[0], "x": rule[1].format({ "e": other.x }), "c": false }
	return no_enemy_member(other, name, line)

# Explains a name that an enemy doesn't have
func no_enemy_member(other: Dictionary, name: String, line: int) -> Dictionary:
	if other.t == "?":
		return compiler.bad()
	var why := hidden_member(other, name, line)
	if why != "":
		return compiler.bad(line, why)
	var known := StgLibrary.ENEMY_VALUES.keys()
	if other.t.contains(":"):
		known += compiler.unit_of(other.t.get_slice(":", 1)).fields.map(func(f): return f.name)
	var hint := "" if other.t.contains(":") else ". For the fields of its class, say which one it is: Puppet left = ..."
	return compiler.bad(line, "an enemy has no .%s%s (it has: %s)%s" % [name, StgCompiler.did_you_mean(name, known), ", ".join(known), hint])

# A value from StgLibrary
func library_value(rule: Array, constant: bool) -> Dictionary:
	var v := { "t": rule[0], "x": rule[1], "c": constant }
	if rule[0] == "Point":
		v["y"] = rule[2]
	return v

# A call that gives a value
func eval_call(node: Dictionary) -> Dictionary:
	var name: String = node.path
	var line: int = node.line
	if compiler.side != StgCompiler.Side.ENEMY and (name in StgLibrary.ENEMY_MATH or name == "random_from"):
		return compiler.bad(line, "%s() isn't for shot types and bombs" % name)
	match name:
		"Bezier":
			if node.args.size() != 4 or node.args.any(func(a): return a.name != ""):
				return compiler.bad(line, "a Bezier takes 4 points: Bezier(start, pull, pull, end)")
			return { "t": "Bezier", "x": "0", "c": true, "points": node.args.map(func(a): return a.value), "scope": compiler.scope }
		"offset":
			var p := compiler.call_writer.bind("Angle angle, Length distance", node.args, line, name)
			return { "t": "Point", "x": "cos(%s, %s)" % [p.angle, p.distance], "y": "sin(%s, %s)" % [p.angle, p.distance], "c": false }
		"angle_to", "distance_to":
			var nodes := compiler.call_writer.bind_nodes("Point target", node.args, line, name)
			if not nodes.has("target"):
				return compiler.bad(line, "%s needs a point, like %s(Player)" % [name, name])
			var v := eval_as("Point", nodes.target)
			compiler.need("Point", v, line, name)
			if v.t != "Point":
				return compiler.bad()
			var is_angle := name == "angle_to"
			return { "t": "Angle" if is_angle else "Length", "x": "%s(%s - $X, %s - $Y)" % ["angle" if is_angle else "dist", v.x, v.y], "c": false }
		"random_from":
			return eval_random_from(node)
		"get_kept_value":
			var values := compiler.call_writer.bind("text name, int start=0", node.args, line, name)
			return { "t": "int", "x": "kept(%d, %s)" % [values.name.hash() & 0x3FFFFFFF, values.start], "c": false }
		"level_point":
			var v := eval_as("Point", compiler.call_writer.bind_nodes("Point at", node.args, line, name).get("at", { "n": "bad", "line": line }))
			compiler.need("Point", v, line, "at")
			return { "t": "Point", "x": join("-", v.x, "$CAMX"), "y": join("-", v.get("y", "0"), "$CAMY"), "c": false }
		"find_nearest":
			var nodes := compiler.call_writer.bind_nodes("class who, Point to", node.args, line, name)
			var to := { "t": "Point", "x": "$X", "y": "$Y" }
			if nodes.has("to"):
				to = eval_as("Point", nodes.to)
				compiler.need("Point", to, line, "to")
			var cls := searched_class(node)
			return { "t": "Enemy" if cls in ["", "Enemy"] else compiler.enemy_type(cls), "c": false,
					"x": "nearest_enemy(%d, %s, %s)" % [compiler.searched.get(cls, 0), to.x, to.get("y", "0")] }
		"count_enemies":
			return { "t": "int", "x": "count_enemies(%d)" % compiler.searched.get(searched_class(node), 0), "c": false }
		"count_bullets":
			var nodes := compiler.call_writer.bind_nodes("Point at, Length radius", node.args, line, name)
			if not nodes.has("at") or not nodes.has("radius"):
				return compiler.bad(line, "count_bullets needs a place and a size: count_bullets(at=Player, radius=60px)")
			var at := eval_as("Point", nodes.at)
			var radius := eval(nodes.radius)
			compiler.need("Point", at, line, "at")
			compiler.need("Length", radius, line, "radius")
			return { "t": "int", "x": "count_bullets(%s, %s, %s)" % [at.x, at.get("y", "0"), radius.x], "c": false }
		"find_all":
			return compiler.bad(line, "find_all goes in a for: for (Enemy one in find_all(Enemy)) { }")
		"start":
			if compiler.side == StgCompiler.Side.ENEMY and in_method():
				compiler.call_writer.write_start(node)
				var running := compiler.new_temp(line)
				compiler.emit("%s = $TASK" % running, line)
				return { "t": "Task", "x": running, "c": false }
	if name == "Background.get_side":
		if compiler.side != StgCompiler.Side.ENEMY:
			return compiler.bad(line, "%s is for stages, enemies and attacks" % name)
		var asked := compiler.call_writer.bind(StgLibrary.GET_SIDE[0], node.args, line, name)
		return { "t": "Plane", "x": "(%s + 1)" % asked.side, "c": false }
	if StgLibrary.SCENERY_MAKERS.has(name) and compiler.side == StgCompiler.Side.ENEMY:
		if not in_method():
			return compiler.bad(line, "%s() only works in a method" % name)
		compiler.call_writer.write_call(node)
		var made := compiler.new_temp(line)
		compiler.emit("%s = %s" % [made, StgLibrary.SCENERY_MAKERS[name][1]], line)
		return { "t": StgLibrary.SCENERY_MAKERS[name][0], "x": made, "c": false }
	if name == "ask" or name.ends_with(".ask"):
		var who := compiler.call_writer.speaker_before_dot(name, line)
		if who != "":
			return compiler.call_writer.eval_question(who, node)
	if compiler.side == StgCompiler.Side.ENEMY and in_method():
		var cleared: Array = compiler.call_writer.cleared_groups(name, line)
		if not cleared.is_empty():
			return { "t": "int", "x": compiler.call_writer.clear_area(cleared[0], node), "c": false }
	if StgLibrary.MATH.has(name):
		return eval_math(node)
	var fired_by := name.get_slice(".", 0)
	if compiler.side == StgCompiler.Side.ENEMY and name.contains(".") and compiler.classes.has(fired_by) and compiler.classes[fired_by].kind == "Bullet":
		var shot := name.substr(fired_by.length() + 1)
		if not shot in StgLibrary.LASERS:
			return compiler.bad(line, "only a laser can be kept in a variable (%s): for bullets, fire them into a Group" % ", ".join(StgLibrary.LASERS))
		if not in_method():
			return compiler.bad(line, "a laser can only be fired in a method")
		compiler.call_writer.write_shot(fired_by, shot, node)
		var laser := compiler.new_temp(line)
		compiler.emit("%s = $LASER" % laser, line)
		return { "t": "Laser", "x": laser, "c": false }
	if compiler.classes.has(name) and compiler.classes[name].kind == "Curve":
		return { "t": "Curve", "x": "0", "c": true, "cls": name, "args": node.args, "scope": compiler.scope }
	if compiler.classes.has(name):
		return compiler.bad(line, "%s is a class: it can't be used as a value%s" % [name, ", but summon(%s, at=...) is one" % name if compiler.classes[name].kind in StgLibrary.THINGS else ""])
	if compiler.side == StgCompiler.Side.ENEMY and name in ["spawn", "summon"]:
		if not in_method():
			return compiler.bad(line, "%s() only works in a method" % name)
		var type := compiler.call_writer.write_spawn(node)
		var who := compiler.new_temp(line)
		compiler.emit("%s = $NEW" % who, line)
		return { "t": type, "x": who, "c": false }
	var found := compiler.call_writer.called_method(name)
	if not found.is_empty() and found[1].type != "void":
		return eval_method(found, node)
	if not found.is_empty() or StgCompiler.is_engine_word(name) or not enemy_before_dot(name, line).is_empty():
		return compiler.bad(line, "%s() doesn't give back a value" % name)
	return compiler.bad(line, "unknown function %s()%s" % [name, StgCompiler.did_you_mean(name, StgLibrary.MATH.keys() + StgCompiler.SPECIAL_MATH)])

# The class find_nearest(Fairy), find_all(Fairy) or count_enemies(Fairy) looks for
func searched_class(node: Dictionary) -> String:
	var cls: String = node.args[0].value.get("path", "") if not node.args.is_empty() else ""
	if cls == "Enemy":
		return cls
	if not compiler.interfaces.has(cls) and (not compiler.classes.has(cls) or not compiler.classes[cls].kind in StgLibrary.THINGS + ["Boss"]):
		compiler.err(node.line, "%s looks for a class that extends Enemy or Boss, an interface, or Enemy for all of them%s" % [node.path, StgCompiler.did_you_mean(cls, compiler.classes.keys() + compiler.interfaces.keys())])
		return ""
	if compiler.searched[cls] >= 1 << StgCompiler.MAX_KINDS:
		compiler.err(node.line, "too many classes are looked for: %d at most" % StgCompiler.MAX_KINDS)
	return cls

# random_from(rainbow): one value of a list
func eval_random_from(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var path: String = node.args[0].value.get("path", "") if node.args.size() == 1 else ""
	var list := compiler.find_name(path.trim_prefix("this."))
	if list.get("k") == "array":
		if not can_use(list, path, line):
			return compiler.bad()
		var which := "rand(0, max(list_size(%d) - 1, 0))" % list.number
		if list.type == "Point":
			if not in_method():
				return compiler.bad(line, "a random point can only be chosen in a method")
			var kept := compiler.new_temp(line)
			compiler.emit("%s = %s" % [kept, which], line)
			which = kept
		return array_item(list, which)
	if list.get("k") != "list":
		return compiler.bad(line, "random_from needs a list, like random_from(rainbow)")
	var number := "rand(0, %d)" % (list.items.size() - 1)
	if list.type == "Point":   # rolled once for its x and y
		if not in_method():
			return compiler.bad(line, "a random point can only be chosen in a method")
		var rolled := compiler.new_temp(line)
		compiler.emit("%s = %s" % [rolled, number], line)
		number = rolled
	var v := { "t": list.type, "c": false, "x": "item(%s, %s)" % [number, ", ".join(list.items.map(func(i): return i.x))] }
	if list.type == "Point":
		v["y"] = "item(%s, %s)" % [number, ", ".join(list.items.map(func(i): return i.y))]
	return v

# wave_height(3): calls a method of the script, its value goes in a variable
func eval_method(found: Array, node: Dictionary) -> Dictionary:
	var line: int = node.line
	var type: String = found[1].type
	if not in_method():
		return compiler.bad(line, "%s() can only be called in a method" % node.path)
	var values := []
	if compiler.side == StgCompiler.Side.ENEMY:
		var args := compiler.call_writer.method_args(node.path, found, node.args, line)
		compiler.emit(compiler.method_call(compiler.method_label(compiler.unit, found[0], found[1].name, compiler.in_event), args), line)
		compiler.style_now = ""
	for name in (["$RES", "$RES2"] if type == "Point" else ["$RES"]):
		values.append(compiler.new_temp(line))
		if compiler.side == StgCompiler.Side.ENEMY:
			compiler.emit("%s = %s" % [values[-1], name], line)
	if compiler.side != StgCompiler.Side.ENEMY:
		compiler.player_writer.write_inline(found, found[1].name, node, values)
	var v := { "t": type, "x": values[0], "c": false }
	if type == "Point":
		v["y"] = values[1]
	return v

# Test for code that runs, where instructions can be written (not the settings
# of a class or its constants)
func in_method() -> bool:
	var s = compiler.scope
	while s != null and not compiler.unit.is_empty():
		if is_same(s, compiler.unit.scope) or is_same(s, compiler.unit.function_scope):
			return true
		s = s.up
	return false

# A function of StgLibrary.MATH
func eval_math(node: Dictionary) -> Dictionary:
	var name: String = node.path
	var line: int = node.line
	var rule: Array = StgLibrary.MATH[name]
	var params := StgLibrary.signature(rule[0])
	var given := compiler.call_writer.bind_nodes(rule[0], node.args, line, name)
	var type := ""   # what T is here: the first value that isn't a plain 0
	var constant := not name in ["random", "random_angle", "choose_by_difficulty"]
	var all := {}
	var values := {}
	for p in params:
		if not given.has(p.name):
			return compiler.bad(line, "%s needs %s" % [name, p.name])
		all[p.name] = eval(given[p.name])
		if p.type == "T" and type == "" and not all[p.name].get("zero", false):
			type = all[p.name].t
	if type == "":
		type = "int"
	if type in StgCompiler.OBJECT_TYPES or StgCompiler.is_enemy(type) or type in ["Point", "text", "place", "class", "Sprite", "null", "Text"] + StgLibrary.HANDLES:
		return compiler.bad(line, "%s works with numbers, not with a %s" % [name, type])
	for p in params:
		compiler.need(type if p.type == "T" else p.type, all[p.name], line, p.name)
		values[p.name] = all[p.name].x
		constant = constant and all[p.name].c
	return { "t": type if rule[1] == "T" else rule[1], "x": rule[2].format(values), "c": constant }

# A condition: an int (0 = false)
func condition(node: Dictionary) -> Dictionary:
	var v := eval(node)
	if StgCompiler.is_enemy(v.t):
		compiler.err(node.get("line", 0), "a condition needs a yes or no: is_alive, or != null")
	elif v.t != "int" and v.t != "?":
		compiler.err(node.get("line", 0), "a condition compares things: write x > 0px, not just x")
	return v

# test ? a : b
func choose(test: Dictionary, a: Dictionary, b: Dictionary, line: int) -> Dictionary:
	var type: String = b.t if a.get("zero", false) else a.t
	if not compiler.fits(type, a) or not compiler.fits(type, b):
		return compiler.bad(line, "both choices of ? : must be the same kind of value")
	if type == "text" or b.t == "text":
		a = as_text_number(a)
		b = as_text_number(b)
		type = "Text"
	if type in StgCompiler.OBJECT_TYPES:
		return compiler.bad(line, "? : can't choose a %s: use if" % type)
	var v := { "t": type, "x": "pick(%s, %s, %s)" % [test.x, a.x, b.x], "c": test.c and a.c and b.c }
	if type == "Point":
		if is_random(test.x):   # it would be rolled twice, once for x and once for y
			return compiler.bad(line, "put the random number in a variable first, then choose the point")
		v["y"] = "pick(%s, %s, %s)" % [test.x, a.y, b.y]
	return v

# Both sides of an operator
func binary(op: String, a: Dictionary, b: Dictionary, line: int) -> Dictionary:
	if a.t == "?" or b.t == "?":
		return compiler.bad()
	if op in ["==", "!="]:
		a = as_text_number(a)
		b = as_text_number(b)
	var constant: bool = a.c and b.c
	if op in ["&&", "||"]:
		compiler.need("int", a, line, op)
		compiler.need("int", b, line, op)
		return { "t": "int", "x": join(op, a.x, b.x), "c": constant }
	if StgCompiler.is_enemy(a.t) and b.t == "Point":
		a = place_of(a)
	elif StgCompiler.is_enemy(b.t) and a.t == "Point":
		b = place_of(b)
	if (StgCompiler.is_enemy(a.t) or StgCompiler.is_enemy(b.t)) and op in ["<", "<=", ">", ">="]:
		return compiler.bad(line, "enemies can only be compared with == and !=")
	if (a.t in StgLibrary.HANDLES + ["Text"] or b.t in StgLibrary.HANDLES + ["Text"]) and op in ["<", "<=", ">", ">="]:
		return compiler.bad(line, "a %s can only be compared with == and !=" % (a.t if a.t in StgLibrary.HANDLES + ["Text"] else b.t))
	if op in ["==", "!=", "<", "<=", ">", ">="]:
		if not (compiler.fits(a.t, b) or compiler.fits(b.t, a)) or a.t in StgCompiler.OBJECT_TYPES or a.t in ["Point", "text", "place", "class", "Sprite"]:
			return compiler.bad(line, "can't compare %s with %s" % [StgCompiler.wanted_text(a.t).get_slice(",", 0), StgCompiler.wanted_text(b.t).get_slice(",", 0)])
		if op in ["==", "!="] and "Angle" in [a.t, b.t]:   # 350deg == -10deg: the same direction, give or take the rounding (one unit)
			var apart := join("%", join("+", join("-", a.x, b.x), "1"), str(GameBoard.ANGLE_UNIT))   # 0 to 2: the same
			return { "t": "int", "x": join("<=" if op == "==" else ">", apart, "2"), "c": constant }
		return { "t": "int", "x": join(op, a.x, b.x), "c": constant }
	if a.t == "Point" and b.t == "Point" and op in ["+", "-"]:
		return { "t": "Point", "x": join(op, a.x, b.x), "y": join(op, a.y, b.y), "c": constant }

	# Player + (6px, -16px), option - (0px, 4px)
	if a.t == "place" and b.t == "Point" and op in ["+", "-"]:
		return { "t": "place", "base": a.base, "x": join(op, a.x, b.x), "y": join(op, a.y, b.y), "c": constant }

	var type := ""
	if a.t in StgLibrary.VALUE_TYPES and b.t in StgLibrary.VALUE_TYPES:
		if op in ["/", "%"] and b.x == "0":
			return compiler.bad(line, "division by zero")
		match op:
			"+", "-":
				if compiler.fits(a.t, b):
					type = a.t
				elif compiler.fits(b.t, a):
					type = b.t
			"*":
				if a.t == "int" or b.t == "int":
					type = b.t if a.t == "int" else a.t
				elif a.t == "Scale" or b.t == "Scale":   # 3px * 1.5x
					return { "t": a.t if b.t == "Scale" else b.t, "x": join("/", join("*", a.x, b.x), "256"), "c": constant }
				elif "Frames" in [a.t, b.t] and a.t != b.t:   # 5px a frame * 30f
					type = b.t if a.t == "Frames" else a.t
			"/":
				if b.t == "int":
					type = a.t
				elif a.t == b.t:
					type = "int"
				elif b.t == "Scale":
					return { "t": a.t, "x": join("/", join("*", a.x, "256"), b.x), "c": constant }
			"%":
				if a.t == b.t:
					type = a.t
	if type == "":
		return compiler.bad(line, "can't %s %s and %s" % [StgCompiler.OP_WORDS[op], StgCompiler.wanted_text(a.t).get_slice(",", 0), StgCompiler.wanted_text(b.t).get_slice(",", 0)])
	return { "t": type, "x": join(op, a.x, b.x), "c": constant }

# "a op b" in ECL, computed now if both are numbers
static func join(op: String, a: String, b: String) -> String:
	if a.is_valid_int() and b.is_valid_int():
		return str(ECLExpr.apply_binary(ECLExpr.BINARY_OPS[op][1], a.to_int(), b.to_int()))
	return "(%s %s %s)" % [a, op, b]

# The opposite of a condition, in ECL
static func negate(v: Dictionary) -> String:
	return str(int(v.x.to_int() == 0)) if v.x.is_valid_int() else "(!%s)" % v.x

# -x in ECL
static func minus_text(x: String) -> String:
	return str(-x.to_int()) if x.is_valid_int() else "(-%s)" % x

# ---------------------------------------------------------------------------
# Lists that can change: their values are kept by the engine (ARA...)
# ---------------------------------------------------------------------------

# Notes a list that the script changes: spots.add(...), spots[2] = ...
func note_changed_list(tokens: Array, at: int) -> void:
	if tokens[at + 1].t == ".":
		compiler.changed_lists[tokens[at].t] = true
		return
	var depth := 0
	for k in range(at + 1, tokens.size() - 1):
		if tokens[k].t == "[" and tokens[k].k == "op":
			depth += 1
		elif tokens[k].t == "]" and tokens[k].k == "op":
			depth -= 1
			if depth == 0:
				if tokens[k + 1].k == "op" and tokens[k + 1].t in StgParser.ASSIGNS + ["++", "--"]:
					compiler.changed_lists[tokens[at].t] = true
				return

# Test for a list that starts empty, or that the script changes
func is_changing_list(node: Dictionary) -> bool:
	return node.n == "var" and node.list and node.value.get("n") == "list" and (node.value.items.is_empty() or compiler.changed_lists.has(StgVisibility.plain_name(node.name)))

# A list that can change: its entry in a scope. Numbers from THREAD_LISTS on
# are shared by the tasks of the enemy (the fields). A list of points is two
# lists, for x and y
func make_array(node: Dictionary, shared: bool, is_field := false) -> Dictionary:
	compiler.check_name(node.name, node.line)
	if compiler.side != StgCompiler.Side.ENEMY:
		compiler.err(node.line, "a list that changes isn't for shot types and bombs")
	var type: String = "Point" if node.type == "Point" else compiler.var_type(node.type, node.line)
	var number := compiler.list_count
	compiler.list_count += 2 if type == "Point" else 1
	if compiler.list_count > EnemyState.THREAD_LISTS:
		compiler.err(node.line, "too many lists that change in this script: %d at most (a list of points counts for two)" % EnemyState.THREAD_LISTS)
	var holds := EnemyState.Holds.NUMBERS
	if StgCompiler.is_enemy(type):
		holds = EnemyState.Holds.ENEMIES
	elif type == "Laser":
		holds = EnemyState.Holds.LASERS
	elif type == "Task":
		holds = EnemyState.Holds.TASKS
	return { "k": "array", "type": type, "number": number + (EnemyState.THREAD_LISTS if shared else 0), "holds": holds,
			"routine": -1 if is_field else compiler.routine }

# Writes its first values
func fill_array(list: Dictionary, node: Dictionary) -> void:
	compiler.emit("ARC %d" % list.number, node.line)
	if list.type == "Point":
		compiler.emit("ARC %d" % (list.number + 1), node.line)
	for item in node.value.items:
		add_to_array(list, eval_as(list.type, item), node.line, node.name)

func add_to_array(list: Dictionary, v: Dictionary, line: int, what: String) -> void:
	compiler.need(list.type, v, line, what)
	compiler.emit("ARA %d %s" % [list.number, v.x], line)
	if list.type == "Point":
		compiler.emit("ARA %d %s" % [list.number + 1, v.get("y", "0")], line)

# The list with that name (this.name too): {} if it isn't one
func find_list_entry(name: String) -> Dictionary:
	var entry := compiler.find_name(name.trim_prefix("this."))
	return entry if entry.get("k") in ["list", "array"] else {}

# Test for a list that this task can use
func can_use(list: Dictionary, name: String, line: int) -> bool:
	if list.routine != -1 and list.routine != compiler.routine:
		compiler.err(line, compiler.other_routine_message(name))
		return false
	return true

# Value number `index` (ECL) of a list that can change
func array_item(list: Dictionary, index: String) -> Dictionary:
	var v := { "t": list.type, "c": false, "x": "list_get(%d, %s)" % [list.number, index] }
	if list.type == "Point":
		v["y"] = "list_get(%d, %s)" % [list.number + 1, index]
	return v

# spots[i], spots[i].x, puppets[i].hp
func eval_array_item(list: Dictionary, node: Dictionary) -> Dictionary:
	var index := eval(node.index)
	compiler.need("int", index, node.line, "the number of a value of " + node.path)
	if not can_use(list, node.path, node.line):
		return compiler.bad()
	if list.type == "Point" and is_random(index.x) and node.member == "":
		return compiler.bad(node.line, "put the random number in a variable first, then read the list")
	var v := array_item(list, index.x)
	if node.member == "":
		return v
	if StgCompiler.is_enemy(list.type):
		return enemy_value(v, node.member, node.line)
	if list.type != "Point" or not node.member in ["x", "y"]:
		return compiler.bad(node.line, "a value of %s has no .%s" % [node.path, node.member])
	return { "t": "Length", "x": v[node.member], "c": false }

# spots[i] = value, spots[i] += value
func write_set_item(node: Dictionary) -> void:
	var list := find_list_entry(node.path)
	if list.get("k") != "array":
		compiler.err(node.line, "%s is const: its values can't change" % node.path if not list.is_empty() else "%s isn't a list" % node.path)
		return
	if not can_use(list, node.path, node.line):
		return
	var index := eval(node.index)
	compiler.need("int", index, node.line, "the number of a value of " + node.path)
	if is_random(index.x):
		compiler.err(node.line, "put the random number in a variable first, then change the list")
	var v := eval_as(list.type, node.value)
	if node.op != "=":
		v = binary(node.op[0], array_item(list, index.x), v, node.line)
	compiler.need(list.type, v, node.line, node.path)
	compiler.emit("ARS %d %s %s" % [list.number, index.x, v.x], node.line)
	if list.type == "Point":
		compiler.emit("ARS %d %s %s" % [list.number + 1, index.x, v.get("y", "0")], node.line)

# spots.add(value), spots.clear()...
func write_list_call(node: Dictionary) -> void:
	var line: int = node.line
	var name: String = node.path.left(node.path.rfind("."))
	var method: String = node.path.substr(name.length() + 1)
	var list := find_list_entry(name)
	if not StgLibrary.LIST_METHODS.has(method):
		compiler.err(line, "a list has no %s()%s (it has: %s)" % [method, StgCompiler.did_you_mean(method, StgLibrary.LIST_METHODS.keys()), ", ".join(StgLibrary.LIST_METHODS.keys())])
		return
	if list.k == "list":
		compiler.err(line, "%s is const: its values can't change" % name)
		return
	if not can_use(list, name, line):
		return
	var rule: Array = StgLibrary.LIST_METHODS[method]
	var nodes := compiler.call_writer.bind_nodes(rule[0], node.args, line, node.path)
	if method == "add":
		if not nodes.has("value"):
			compiler.err(line, "%s needs a value: %s" % [node.path, StgCompiler.wanted_text(list.type)])
			return
		add_to_array(list, eval_as(list.type, nodes.value), line, node.path)
		return
	if method == "remove" and list.type == "Point":
		compiler.err(line, "a point is removed by its number: %s.remove_at(0)" % name)
		return
	var values := compiler.call_writer.bind(rule[0].replace("T ", list.type + " "), node.args, line, node.path)
	for number in ([list.number, list.number + 1] if list.type == "Point" else [list.number]):
		values["list"] = str(number)
		compiler.emit(rule[1].format(values), line)
