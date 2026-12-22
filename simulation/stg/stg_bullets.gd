extends RefCounted
class_name StgBullets

# ---------------------------------------------------------------------------
# Writes the setup of a Bullet class, its steps and its curve (a part of
# StgCompiler).
# ---------------------------------------------------------------------------

var compiler: StgCompiler:   # weakly: it holds this part
	get:
		return compiler_ref.get_ref()
var compiler_ref: WeakRef

func _init(p_compiler: StgCompiler) -> void:
	compiler_ref = weakref(p_compiler)

# ---------------------------------------------------------------------------
# Bullets and curves
# ---------------------------------------------------------------------------

# The ECL that sets up a Bullet class, some settings changed: { text, c }
func bullet_ecl(cls: String, changed: Dictionary, line: int) -> Dictionary:
	var fields := bullet_fields(cls, changed, line)
	var settings := compiler.player_writer.class_settings(cls, changed, line, fields)
	var values: Dictionary = settings.values
	var given: Dictionary = settings.given
	var constant: bool = settings.c
	values["trail_varies"] = " 1" if given.has("trail") and has_random(values.trail.trim_suffix("__trail")) else ""
	if not given.has("shape") or not given.has("color"):
		compiler.err(compiler.classes[cls].line, "%s needs a shape and a color: shape = Shape.RICE; color = Color.RED;" % cls)
		return { "text": "BST 0 0", "c": true }
	if given.has("bounces") and given.has("wraps"):
		compiler.err(line, "a bullet can bounce or wrap, not both")
	if given.has("bounce_from") and not given.has("bounces"):
		compiler.err(line, "bounce_from needs bounces: give %s bounces = 1; (or more)" % cls)

	var text := PackedStringArray()
	var resets := compiler.classes.values().any(func(c): return c.kind == "Bullet" and not c.methods.is_empty())
	resets = resets or compiler.classes.keys().any(func(c): return compiler.classes[c].kind == "Bullet" and not compiler.class_fields(c).is_empty())
	for rule in StgLibrary.STYLE_BEHAVIORS:
		resets = resets or rule[0].any(func(n): return compiler.setting_names.has(n) and n != "hp")   # enemies have an hp too
	resets = resets or compiler.bullets_have_hp or compiler.classes.values().any(func(c): return c.kind == "Bullet" and c.settings.has("hp"))
	if resets:
		text.append("BRS")
	text.append(StgLibrary.STYLE_LOOK.format(values))
	for rule in StgLibrary.STYLE_BEHAVIORS:
		if rule[0].any(func(n): return given.has(n)):
			text.append(rule[1].format(values))
	for rule in StgLibrary.STYLE_KEPT:
		if rule[0].any(func(n): return compiler.setting_names.has(n)):
			text.append(rule[1].format(values))
	var number := compiler.group_number(cls, values.group, line)
	if not compiler.groups.is_empty() or not compiler.tagged.is_empty():
		text.append("BGP %d" % number)
	if not fields.is_empty():
		var carried := PackedStringArray(compiler.class_fields(cls).map(func(f): return fields[f.name].v.x))
		constant = constant and not "".join(carried).contains("$")
		text.append("BVL " + " ".join(carried))
	if not compiler.find_method(cls, "on_burst").is_empty():
		text.append("BEV " + compiler.thread_label(compiler.bullet_unit(cls), "on_burst", true))
	var death := compiler.find_method(cls, "on_death")
	if not death.is_empty():
		if not given.has("hp"):
			compiler.err(death[1].line, "on_death runs when a bullet is shot down: give %s an hp = 5; (or another amount)" % cls)
		text.append("BDE " + compiler.thread_label(compiler.bullet_unit(cls), "on_death", true))
	var bounce := compiler.find_method(cls, "on_bounce")
	if not bounce.is_empty():
		if not given.has("bounces"):
			compiler.err(bounce[1].line, "on_bounce needs walls to bounce on: give %s bounces = 1; (or more)" % cls)
		text.append("BWE " + compiler.thread_label(compiler.bullet_unit(cls), "on_bounce", true))

	var touch := compiler.find_method(cls, "on_touch")
	if not touch.is_empty() and touch[1].params.size() == 1:
		text.append("BTC %d %s" % [compiler.group_bits(touch[1].params[0].type), compiler.thread_label(compiler.bullet_unit(cls), "on_touch", true)])

	var steps := []
	var main := compiler.find_method(cls, "main")
	if not main.is_empty():
		read_steps(main[0], main[1].body, steps)
	if steps.size() > BulletState.MAX_STEPS:
		compiler.err(main[1].line, "a bullet has %d steps at most, %s has %d" % [BulletState.MAX_STEPS, cls, steps.size()])
	var here := compiler.scope
	for item in steps:
		var name: String = item.node.path
		if name.begins_with("burst") and compiler.find_method(cls, "on_burst").is_empty():
			compiler.err(item.node.line, "%s() runs on_burst: give %s a void on_burst() { }" % [name, cls])
		if name == "vanish" and not compiler.find_method(cls, "on_burst").is_empty():
			compiler.err(item.node.line, "%s has an on_burst: burst() runs it, or leave on_burst out to just vanish" % cls)
		compiler.scope = { "names": fields, "up": compiler.class_scope(item.cls) }
		if name == "move_along":
			var path := compiler.call_writer.follow_ecl(item.node)
			constant = constant and not path.contains("$")
			text.append(path)
			continue
		var step: String = StgLibrary.STEPS[name][1].format(compiler.call_writer.bind(StgLibrary.STEPS[name][0], item.node.args, item.node.line, name))
		constant = constant and not step.contains("$") and not step.contains("rand(")
		text.append("BSQ " + step)
	compiler.scope = here
	return { "text": "\n".join(text), "c": constant }

# The label that sets up the bullets of a trail, "" for null
func trail_label(cls: String, value: Dictionary, line: int) -> String:
	var name: String = value.get("path", "")
	if name == "null":
		return ""
	if not compiler.classes.has(name) or compiler.classes[name].kind != "Bullet":
		compiler.err(line, "trail needs a Bullet class, like trail = Spark;")
		return ""
	# What it leaves may leave something too, but not itself: there'd be no end
	var left := name
	var seen := []
	while left != "" and not left in seen:
		if left == cls:
			compiler.err(line, "%s would leave itself behind, again and again: use another class for the trail" % cls)
			return ""
		seen.append(left)
		left = compiler.get_setting(left, "trail").get("value", {}).get("path", "")
	var label := name + "__trail"
	if not compiler.trails.has(label):
		compiler.trails[label] = true
		compiler.queue.append(write_trail.bind(label, name, line))
	return label

# Test for random values in a Bullet class: each of its bullets is set up on its own
func has_random(cls: String) -> bool:
	for c in compiler.parents(cls):
		if str([compiler.classes[c].settings, compiler.classes[c].fields, compiler.classes[c].methods.get("main", {})]).contains("random"):
			return true
	return false

# Writes what sets up the bullets of a trail (BTR)
func write_trail(label: String, cls: String, line: int) -> void:
	compiler.begin_routine(compiler.bullet_unit(cls), cls, compiler.globals, "TEN", true)
	compiler.emit(label + ":", line)
	compiler.emit(bullet_ecl(cls, {}, line).text, line)
	compiler.emit("TEN", line)

# The fields of a bullet being fired, as names its settings and its main can
# use. A value that isn't a plain one is worked out once, in a variable
func bullet_fields(cls: String, changed: Dictionary, line: int) -> Dictionary:
	var names := {}
	var here := compiler.scope
	for f in compiler.class_fields(cls):
		var found: Dictionary = changed.get(f.name, compiler.get_setting(cls, f.name))
		if found.is_empty():
			found = { "value": f.value, "line": f.line, "cls": cls }
		compiler.scope = found.scope if found.has("scope") else compiler.class_scope(found.cls)
		var v := compiler.evaluator.eval(found.value)
		compiler.scope = here
		var type := compiler.var_type(f.type, f.line)
		compiler.need(type, v, found.line, f.name)
		if not v.c and not v.x.trim_prefix("$").is_valid_int():
			var temp := compiler.new_temp(line)
			compiler.emit("%s = %s" % [temp, v.x], line)
			v.x = temp
		names[f.name] = { "k": "value", "v": { "t": type, "x": v.x, "c": v.c } }
		names["this." + f.name] = names[f.name]
	return names

# The steps of a bullet's main, into list: { node, cls }. cls: the class it's in
func read_steps(cls: String, body: Array, list: Array) -> void:
	for node in body:
		var path: String = node.get("path", "")
		if node.n == "block":
			read_steps(cls, node.body, list)
		elif node.n == "repeat":
			var here := compiler.scope
			compiler.scope = compiler.class_scope(cls)
			var count := compiler.evaluator.eval(node.count)
			compiler.scope = here
			if not count.x.is_valid_int():
				compiler.err(node.line, "a bullet can only repeat a fixed number of times")
				continue
			for i in mini(count.x.to_int(), BulletState.MAX_STEPS + 1):
				read_steps(cls, node.body, list)
		elif node.n == "call" and path == "super.main":
			var above := compiler.find_method(compiler.classes[cls].parent, "main")
			if above.is_empty():
				compiler.err(node.line, "%s has no main()" % compiler.classes[cls].parent)
			else:
				read_steps(above[0], above[1].body, list)
		elif node.n == "call" and StgLibrary.STEPS.has(path.trim_prefix("this.")):
			list.append({ "node": { "path": path.trim_prefix("this."), "args": node.args, "line": node.line }, "cls": cls })
		elif node.n == "call" and StgLibrary.RENAMED.has(path):
			compiler.err(node.line, "%s is now called %s" % [path, StgLibrary.RENAMED[path]])
		elif node.n == "call":
			compiler.err(node.line, "a bullet has no %s()%s (it has %s)" % [path, StgCompiler.did_you_mean(path, StgLibrary.STEPS.keys()), ", ".join(StgLibrary.STEPS.keys())])
		else:
			compiler.err(node.line, "a bullet's main is a fixed list of steps: no variables, if or endless loops (thousands of bullets run it at once)")

# Rose(petals=5): the ECL that makes it this thread's curve
func shape_ecl(curve: Dictionary, line: int) -> String:
	var cls: String = curve.cls
	var types := {}
	var fields := compiler.evaluator.given_fields(cls, line)
	for name in fields:
		types[name] = compiler.var_type(fields[name].type, fields[name].line)
	var settings: String = StgLibrary.CLASSES.Curve
	var signature := ", ".join(types.keys().map(func(n): return "%s %s" % [types[n], n]) + [settings])
	var nodes := compiler.call_writer.bind_nodes(signature, compiler.evaluator.open_args(cls, curve.args, line), line, cls)
	var changed := {}
	for p in StgLibrary.signature(settings):
		if nodes.has(p.name):
			changed[p.name] = { "value": nodes[p.name], "scope": curve.scope }
			nodes.erase(p.name)
	var ends := compiler.player_writer.class_settings(cls, changed, line)
	var given := []
	var args := []
	var here := compiler.scope
	compiler.scope = curve.scope
	for name in nodes:
		var v := compiler.evaluator.eval_as(types[name], nodes[name])
		compiler.need(types[name], v, line, name)
		given.append({ "name": fields[name].name, "x": v.x if v.c else "$%d" % args.size() })
		if not v.c:
			args.append(v.x)
	compiler.scope = here
	if args.size() > StgCompiler.MAX_PARAMS:
		compiler.err(line, "%d values that change during the game: %d at most" % [args.size(), StgCompiler.MAX_PARAMS])
		return ""
	return StgCalls.ecl_call(["CRV", compiler.curve_label(cls, given), ends.values.start, ends.values.end], args)

# The points of a Bezier as ECL: 8 numbers, or 6 to move along it (it starts
# from where the enemy is)
func curve_ecl(curve: Dictionary, moving: bool, line: int) -> String:
	var text := PackedStringArray()
	var here := compiler.scope
	compiler.scope = curve.scope
	for i in 4:
		var v := compiler.evaluator.eval_as("Point", curve.points[i])
		compiler.need("Point", v, line, "point %d of the curve" % (i + 1))
		if moving and i == 0:
			if v.t == "Point" and v.x != compiler.mover:
				compiler.err(line, "move_along starts from where the enemy is: the curve's first point must be %s" % ({ "$SELFX": "This", "$PX": "Player" }.get(compiler.mover, "that enemy")))
			continue
		text.append("%s %s" % [v.x, v.get("y", "0")])
	compiler.scope = here
	return " ".join(text)
