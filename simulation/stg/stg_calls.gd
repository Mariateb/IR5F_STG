extends RefCounted
class_name StgCalls

# ---------------------------------------------------------------------------
# Writes the calls: the engine's functions, the script's methods, spawning,
# orders to others, formations (a part of StgCompiler).
# ---------------------------------------------------------------------------

var compiler: StgCompiler:   # weakly: it holds this part
	get:
		return compiler_ref.get_ref()
var compiler_ref: WeakRef

func _init(p_compiler: StgCompiler) -> void:
	compiler_ref = weakref(p_compiler)

# ---------------------------------------------------------------------------
# Calls
# ---------------------------------------------------------------------------

# The method a call means: attack(), this.attack() or super.attack().
# [the class it's in, the method], [] if there's none
func called_method(path: String) -> Array:
	if compiler.unit.is_empty():
		return []
	var name := path
	var cls: String = compiler.unit.cls
	if path.begins_with("this."):
		name = path.substr(5)
	elif path.begins_with("super."):
		if compiler.owner == "":   # outside the classes
			return []
		name = path.substr(6)
		cls = compiler.classes[compiler.owner].parent
	return [] if name.contains(".") else compiler.find_method(cls, name)

# Writes a call
func write_call(node: Dictionary) -> void:
	var name: String = node.path
	var line: int = node.line
	var found := called_method(name)
	var object := name.get_slice(".", 0)
	var other := compiler.evaluator.enemy_before_dot(name, line)
	var task := compiler.evaluator.task_before_dot(name)
	var handle := compiler.evaluator.handle_before_dot(name)
	var talker := speaker_before_dot(name, line)
	var bullet := compiler.bullet_before_dot(name)
	if talker != "":
		write_talk(talker, node)
	elif not bullet.is_empty():
		compiler.write_bullet_order(bullet, node)
	elif not handle.is_empty():
		write_handle_order(handle, node)
	elif not task.is_empty():
		if name.ends_with(".stop"):
			bind("", node.args, line, name)
			compiler.emit("TKI " + task.x, line)
		else:
			compiler.err(line, "a Task can't %s(): it has stop() and is_running" % name.get_slice(".", name.get_slice_count(".") - 1))
	elif compiler.evaluator.find_list_entry(name.left(maxi(name.rfind("."), 0))).get("k") in ["array", "list"]:
		compiler.evaluator.write_list_call(node)
	elif is_group(name.left(maxi(name.rfind("."), 0))):
		write_group_call(name.left(name.rfind(".")), name.get_slice(".", name.get_slice_count(".") - 1), node)
	elif not other.is_empty():
		write_order(other, node)
	elif not found.is_empty():
		var method := name.get_slice(".", name.get_slice_count(".") - 1)
		if compiler.side != StgCompiler.Side.ENEMY:
			compiler.player_writer.write_inline(found, method, node)
		else:
			var args := method_args(name, found, node.args, line)
			compiler.emit(compiler.method_call(compiler.method_label(compiler.unit, found[0], method, compiler.in_event), args), line)
		compiler.style_now = ""   # it may have set another one
	elif name.begins_with("super.") and compiler.owner == "":
		compiler.err(line, "super is for the methods of a class")
	elif name.begins_with("super."):
		compiler.err(line, "%s extends %s, which has no %s()" % [compiler.owner, compiler.classes[compiler.owner].parent, name.substr(6)])
	elif name.contains(".") and compiler.classes.has(object):
		write_class_call(object, node)
	elif compiler.side != StgCompiler.Side.ENEMY:
		write_player_call(node)
	elif name in StgCompiler.SPECIAL:
		write_special(node)
	elif name in StgLibrary.DRAWING and compiler.method_now != StgLibrary.DRAW_HOOK:
		compiler.err(line, "%s goes in void on_draw() { }, which runs every frame" % name)
	elif name == "complete_goal" and compiler.classes[compiler.unit.cls].kind in StgLibrary.ATTACKS and compiler.text_setting(compiler.unit.cls, "goal").trim_prefix("\"").trim_suffix("\"") == "":
		compiler.err(line, "complete_goal() is for a card with a goal: goal = \"Graze 100 bullets\";")
	elif compiler.unit.has("is_shared") and name in StgLibrary.ENEMY_ORDERS and not name in StgLibrary.TEAM_CARD_ORDERS:
		compiler.err(line, "a TeamCard isn't on the field, its bosses are: This.bosses[0].%s(...)" % name)
	elif name == "clear_bullets" and has_area(node):
		clear_area(["-1"], node)
	elif StgLibrary.FUNCTIONS.has(name):
		var rule: Array = StgLibrary.FUNCTIONS[name]
		var values := bind(rule[0], node.args, line, name)
		if name == "set_hp" and compiler.unit.has("bottom"):
			values.hp = StgExpressions.join("+", compiler.unit.bottom, values.hp)   # in an attack: its own HP
		write_template(template_of(rule, values), values, node.args, rule[0], line)
		if values.get("wait", "0") != "0" and name in StgCompiler.MOVES_WITH_WAIT:
			if not values.wait.is_valid_int():
				compiler.err(line, "wait is true or false")
			write_special({ "path": "wait_for_move", "args": [], "line": line })
		elif values.get("wait", "0") != "0" and name in StgCompiler.TURNS_WITH_WAIT:
			if values.time == "0":
				compiler.err(line, "%s goes on forever without a time: give it one to wait for its end" % name)
			compiler.emit("PAU " + values.time, line)
	elif object == "Player" and name.trim_prefix("Player.") in StgLibrary.PLAYER_ORDERS:
		write_mover_order("-2", "$PX", name.trim_prefix("Player."), node)
	else:
		unknown_call(node, StgLibrary.FUNCTIONS.keys() + StgCompiler.SPECIAL)

# Who a say(), show_portrait() or hide_portrait() is for (the WHO of DSY):
# boss.say(...), Player.say(...), say(...). "" for any other call
func speaker_before_dot(name: String, line: int) -> String:
	if not name.get_slice(".", name.get_slice_count(".") - 1) in StgLibrary.TALK or not called_method(name).is_empty():
		return ""
	var before := name.left(maxi(name.rfind("."), 0))
	if StgLibrary.SPEAKERS.has(before):
		return str(StgLibrary.SPEAKERS[before])
	return compiler.evaluator.enemy_before_dot(name, line).get("x", "")

# boss.say("..."), Player.show_portrait(): speech bubbles and portraits
func write_talk(who: String, node: Dictionary) -> void:
	var line: int = node.line
	var what: String = node.path.get_slice(".", node.path.get_slice_count(".") - 1)
	if compiler.side != StgCompiler.Side.ENEMY or compiler.in_event:
		compiler.err(line, "%s() is for enemies, bosses, attacks, stages and dialogues" % what)
		return
	if what == "ask":
		eval_question(who, node)
		return
	var kind: String = compiler.classes[compiler.unit.cls].kind
	if kind == "Stage" and who == str(DialogueState.SELF):
		compiler.err(line, "a stage isn't on the field: say who, like This.boss.%s(...) or Player.%s(...)" % [what, what])
		return
	var rule: Array = StgLibrary.TALK[what]
	var values := bind(rule[0], node.args, line, node.path)
	values["who"] = who
	if what == "say" and values.time == "0" and kind == "Dialogue":
		values.time = compiler.setting_value(compiler.unit.cls, "line_time").x
	if what == "say" and kind == "Dialogue" and not node.args.any(func(a): return a.name == "offset") and node.args.size() < 4:
		var moved := compiler.setting_value(compiler.unit.cls, "offset")
		values.offset = "%s %s" % [moved.x, moved.y]
	if values.has("text"):
		if values.text.length() > StgLibrary.MAX_SAY:
			compiler.err(line, "%d letters don't fit in a bubble: %d at most, say the rest in another one" % [values.text.length(), StgLibrary.MAX_SAY])
		elif values.text.contains("\n"):
			compiler.err(line, "the lines of a bubble are cut by the engine: write the text on one line")
			return
	compiler.emit(rule[1].format(values), line)
	if what == "say" and kind == "Dialogue":   # until it's passed
		var top := compiler.new_label("say")
		compiler.emit("%s:\nPAU 1\nJMP %s ($SAYING == 1)" % [top, top], line)

# boss.ask("Fight?", "Yes", "No"): the number of the answer, 0 for the first
func eval_question(who: String, node: Dictionary) -> Dictionary:
	var line: int = node.line
	if compiler.side != StgCompiler.Side.ENEMY or not compiler.evaluator.in_method() or compiler.classes[compiler.unit.cls].kind != "Dialogue":
		return compiler.bad(line, "ask() goes in a Dialogue, where the game waits for the answer")
	var said := []
	for a in node.args:
		var v := compiler.evaluator.eval(a.value)
		if not v.t in ["text", "Text"] or a.name != "" or v.x.contains("\n"):
			return compiler.bad(line, "ask takes a question and its answers: This.boss.ask(\"Fight?\", \"Yes\", \"No\")")
		said.append(compiler.evaluator.text_in_ecl(v, line))
	if said.size() < 3 or said.size() > StgLibrary.MAX_ANSWERS + 1:
		return compiler.bad(line, "a question has 2 to %d answers: This.boss.ask(\"Fight?\", \"Yes\", \"No\")" % StgLibrary.MAX_ANSWERS)
	if said[0].length() > StgLibrary.MAX_SAY:
		return compiler.bad(line, "%d letters don't fit in a bubble: %d at most" % [said[0].length(), StgLibrary.MAX_SAY])
	var moved := compiler.setting_value(compiler.unit.cls, "offset")
	compiler.emit("DSY %s 0 0 %s %s | \"%s\"" % [who, moved.x, moved.y, said[0]], line)
	for text in said.slice(1):
		compiler.emit("DCH | \"%s\"" % text, line)
	var top := compiler.new_label("ask")
	compiler.emit("%s:\nPAU 1\nJMP %s ($SAYING == 1)" % [top, top], line)
	var chosen := compiler.new_temp(line)
	compiler.emit("%s = $ANSWER" % chosen, line)
	return { "t": "int", "x": chosen, "c": false }

# beam.turn(45deg, over=60f), water.set_opacity(0x): orders to one laser, one plane, one object
func write_handle_order(handle: Dictionary, node: Dictionary) -> void:
	var type: String = handle.type
	var methods: Dictionary = StgLibrary.HANDLE_METHODS[type]
	if not methods.has(handle.member):
		compiler.err(node.line, "a %s has no %s()%s (it has: %s)" % [type, handle.member, StgCompiler.did_you_mean(handle.member, methods.keys()), ", ".join(methods.keys())])
		return
	var rule: Array = methods[handle.member]
	var values := bind(rule[0], node.args, node.line, node.path)
	values[type.to_lower()] = handle.x
	compiler.emit(rule[1].format(values), node.line)

# left.move_to(...), left.start(attack(3)): another enemy does it
func write_order(other: Dictionary, node: Dictionary) -> void:
	var line: int = node.line
	var method: String = node.path.get_slice(".", node.path.get_slice_count(".") - 1)
	var cls: String = other.t.get_slice(":", 1) if other.t.contains(":") else ""
	if method == "start":
		var what := only_argument(node)
		var name: String = what.get("path", "")
		if cls == "":
			compiler.err(line, "to start a method of its class, say which class it is: Puppet left = summon(Puppet, ...);")
			return
		var member := compiler.visibility.find(cls, name, "methods", line) if compiler.classes.has(cls) else { "name": name }
		if member.get("hidden", "") != "":
			compiler.err(line, member.hidden)
			return
		var found := compiler.find_method(cls, member.name) if not member.is_empty() else []
		if found.is_empty():
			compiler.err(line, "start needs a method of %s%s" % [cls, StgCompiler.did_you_mean(name, compiler.method_names(cls))])
			return
		write_start_order(other.x, cls, member.name, method_args(name, found, what.get("args", []), line), line)
	elif method in StgLibrary.ENEMY_ORDERS:
		write_mover_order(other.x, "enemy_x(%s)" % other.x, method, node)
	elif cls != "" and not compiler.find_method(cls, method).is_empty():
		compiler.err(line, "another enemy runs its methods by itself: %s(%s(...))" % [node.path.trim_suffix(method) + "start", method])
	elif cls != "" and compiler.visibility.find(cls, method, "methods", line).get("hidden", "") != "":
		compiler.err(line, compiler.visibility.find(cls, method, "methods", line).hidden)
	elif StgLibrary.RENAMED.has(method):
		compiler.err(line, "%s is now called %s" % [method, StgLibrary.RENAMED[method]])
	else:
		compiler.err(line, "an enemy can't be told to %s()%s (it can: start, %s)" % [method, StgCompiler.did_you_mean(method, ["start"] + StgLibrary.ENEMY_ORDERS), ", ".join(StgLibrary.ENEMY_ORDERS)])

# An order to another enemy, or to the player. x: where it is
func write_mover_order(who: String, x: String, method: String, node: Dictionary) -> void:
	var rule: Array = StgLibrary.FUNCTIONS[method]
	compiler.mover = x
	var values := bind(rule[0], node.args, node.line, node.path)
	compiler.mover = "$SELFX"
	if values.get("wait", "0") != "0":
		compiler.err(node.line, "wait=true is for this enemy's own moves: use %s" % ("wait(%s)" % "..." if method in StgCompiler.TURNS_WITH_WAIT else "wait_until(!%s.is_moving)" % node.path.trim_suffix("." + method)))
	write_template(template_of(rule, values), values, node.args, rule[0], node.line, "EOR %s\n" % who)

# Another enemy starts a method: the version of its own class, which can be one
# that extends the class the script knows, or that has the interface it knows
func write_start_order(who: String, cls: String, name: String, args: Array, line: int) -> void:
	var has_own := compiler.classes.has(cls) and not compiler.is_abstract(cls)   # something can be this very class
	var end := ""
	for c in compiler.classes:
		if c == cls or compiler.is_abstract(c) or not cls in compiler.kinds_of(c) or not compiler.classes[c].kind in StgLibrary.ENEMY_KINDS + ["Stage"] \
				or (has_own and not replaces_methods(c, cls)):
			continue
		if end == "":
			end = compiler.new_label("started")
		var other := compiler.new_label("other")
		compiler.emit("JMP %s (enemy_class(%s) != %d)" % [other, who, compiler.class_number(c)], line)
		compiler.emit(ecl_call(["ETG", who, compiler.thread_label(compiler.unit_of(c), name)], args), line)
		compiler.emit("JMP %s\n%s:" % [end, other], line)
	if has_own:
		compiler.emit(ecl_call(["ETG", who, compiler.thread_label(compiler.unit_of(cls), name)], args), line)
	if end != "":
		compiler.emit(end + ":", line)

# Test for a class with its own version of a method of a class it extends. (Any
# of them: the one that's started may call it)
func replaces_methods(cls: String, from: String) -> bool:
	var names := compiler.method_names(from).filter(func(m): return not m in StgLibrary.ENGINE_METHODS[compiler.classes[from].kind])
	return names.any(func(m): return compiler.find_method(cls, m)[0] != compiler.find_method(from, m)[0])

# Explains a call that means nothing
func unknown_call(node: Dictionary, known: Array) -> void:
	var name: String = node.path
	var short := name.get_slice(".", name.get_slice_count(".") - 1)
	if StgLibrary.RENAMED.has(short):
		compiler.err(node.line, "%s is now called %s" % [short, StgLibrary.RENAMED[short]])
	elif StgLibrary.SHOTS.has(name):
		compiler.err(node.line, "bullets are fired from their class: Rice.%s(...)" % name)
	elif StgLibrary.MATH.has(name) or name in StgCompiler.SPECIAL_MATH:
		compiler.err(node.line, "%s() gives a value: use it in an expression" % name)
	elif compiler.classes.has(name):
		compiler.err(node.line, "%s does nothing on its own%s" % [name, ": spawn(%s(), at=...)" % name if compiler.classes[name].kind in StgLibrary.ENEMY_SIDE else (": run(%s()), or start(%s())" % [name, name] if is_pattern(name) else (": fire_along(%s(), ...) or move_along(%s(), ...)" % [name, name] if compiler.classes[name].kind == "Curve" else ""))])
	elif compiler.side == StgCompiler.Side.SHOT and StgLibrary.BOMB_FUNCTIONS.has(name):
		compiler.err(node.line, "%s() is for bombs" % name)
	elif compiler.side != StgCompiler.Side.ENEMY and (StgLibrary.FUNCTIONS.has(name) or name in StgCompiler.SPECIAL):
		compiler.err(node.line, "%s() isn't for shot types and bombs" % name)
	elif StgLibrary.STEPS.has(name):
		compiler.err(node.line, "%s() is for a bullet's main() (or Rice.all.%s(...))" % [name, name])
	else:
		known = known + StgLibrary.TALK.keys() + (compiler.method_names(compiler.unit.cls) if not compiler.unit.is_empty() else [])
		compiler.err(node.line, "unknown function %s()%s" % [name, StgCompiler.did_you_mean(name, known)])

# A function of a shot type or a bomb
func write_player_call(node: Dictionary) -> void:
	if compiler.at_bomb_end and node.path == "wait":
		compiler.err(node.line, "on_end can't wait: the bomb is over")
		return
	for table in [StgLibrary.PLAYER_FUNCTIONS, StgLibrary.BOMB_FUNCTIONS if compiler.side == StgCompiler.Side.BOMB else {}]:
		if table.has(node.path):
			compiler.emit(table[node.path][1].format(bind(table[node.path][0], node.args, node.line, node.path)), node.line)
			return
	unknown_call(node, StgLibrary.PLAYER_FUNCTIONS.keys() + StgLibrary.BOMB_FUNCTIONS.keys())

# Rice.fire_ring(...), Rice.all.freeze(...), YinYangOrb.fire(...)
func write_class_call(cls: String, node: Dictionary) -> void:
	var line: int = node.line
	var kind: String = compiler.classes[cls].kind
	var method: String = node.path.substr(cls.length() + 1)
	if kind == "PlayerShot":
		if compiler.side == StgCompiler.Side.ENEMY:
			compiler.err(line, "%s is a shot of the player's: an enemy fires Bullet classes" % cls)
		elif method != "fire":
			compiler.err(line, "a PlayerShot only has fire()")
		else:
			compiler.player_writer.write_player_shot(cls, node)
	elif kind != "Bullet":
		compiler.err(line, "%s isn't a Bullet class" % cls)
	elif compiler.side != StgCompiler.Side.ENEMY:
		compiler.err(line, "%s is a Bullet: a shot type or a bomb fires PlayerShot classes" % cls)
	elif method.begins_with("all."):
		write_group_call(cls, method.substr(4), node)
	elif StgLibrary.SHOTS.has(method):
		write_shot(cls, method, node)
	else:
		compiler.err(line, "a Bullet has no %s()%s" % [method, StgCompiler.did_you_mean(method, StgLibrary.SHOTS.keys())])

# The functions with their own code
func write_special(node: Dictionary) -> void:
	var line: int = node.line
	match node.path:
		"spawn", "summon":
			write_spawn(node)
		"spawn_row", "spawn_ring", "summon_row", "summon_ring":
			write_formation(node)
		"start":
			write_start(node)
		"run":
			write_run(node)
		"print":
			write_print(node)
		"stop_other_tasks":
			compiler.emit("TKA", line)
			compiler.attack_writer.write_clock(line)   # not the one that ends the attack
		"end_attack":
			if compiler.unit.has("bottom"):
				compiler.emit("EHS %s\nPAU 1" % compiler.unit.bottom, line)
			elif not compiler.unit.get("is_checked", false):
				compiler.err(line, "end_attack() is for the attacks of a boss")
		"wait_until":
			var given := bind_nodes("int condition", node.args, line, node.path)
			if not given.has("condition"):
				compiler.err(line, "wait_until needs a condition, like enemy_count == 0")
				return
			var top := compiler.new_label("until")
			var done := compiler.new_label("done")
			compiler.emit(top + ":", line)
			var test: String = compiler.evaluator.condition(given.condition).x
			if compiler.classes[compiler.unit.cls].kind == "Stage":   # skipping to a section: nobody is there to make it happen
				test = "((%s) || $SKIPPING)" % test
			compiler.emit("JMP %s %s" % [done, test], line)
			compiler.emit("PAU 1\nJMP %s\n%s:" % [top, done], line)
		"send", "wait_for_message":
			var values := bind("text message", node.args, line, node.path)
			var number := compiler.message_number(values.message, line, compiler.sent if node.path == "send" else compiler.awaited)
			if node.path == "send":
				compiler.emit("MSG " + number, line)
				return
			var top := compiler.new_label("listen")
			compiler.emit("%s:\nPAU 1\nJMP %s (got_message(%s) == 0)" % [top, top, number], line)
		"wait_for_beat":
			var beats := 256
			if not node.args.is_empty():
				var number: Dictionary = node.args[0].value
				if node.args.size() > 1 or number.get("n") != "number" or not number.unit in ["", "x"] or number.v <= 0:
					compiler.err(line, "wait_for_beat takes a number of beats: wait_for_beat(4) waits for the next group of 4")
					return
				beats = maxi(roundi(number.v * 256.0), 1)
			compiler.emit("PAU to_beat(%d)" % beats, line)
		"load_map":
			write_map(node)
		"restart_from":
			var from: String = "" if node.args.is_empty() else bind("text section", node.args, line, node.path).section
			if from != "":
				compiler.restarts[from] = line
			compiler.emit("RST | \"%s\"\nPAU 1" % from, line)
		"go_to":
			var cls: String = only_argument(node).get("path", "")
			if not compiler.classes.has(cls) or compiler.classes[cls].kind != "Stage":
				compiler.err(line, "go_to needs a class that extends Stage%s" % StgCompiler.did_you_mean(cls, compiler.classes.keys().filter(func(c): return compiler.classes[c].kind == "Stage")))
				return
			compiler.emit("NXT %s\nPAU 1" % compiler.entry_label(cls, []), line)
		"keep_value":
			var values := bind("text name, int value", node.args, line, node.path)
			compiler.emit("KEP %d %s" % [values.name.hash() & 0x3FFFFFFF, values.value], line)
		"section":
			if compiler.classes[compiler.unit.cls].kind != "Stage":
				compiler.err(line, "section() is for a stage")
				return
			var name: String = bind("text name", node.args, line, "section").name
			compiler.sections[name.trim_prefix("\"").trim_suffix("\"")] = line
			compiler.emit("SEC " + name, line)
		"show_title":
			var cls: String = compiler.unit.cls
			var time: String = bind("Frames time=180", node.args, line, node.path).time
			if compiler.classes[cls].kind != "Stage":
				compiler.err(line, "show_title() is for a stage")
				return
			if compiler.text_setting(cls, "title") == "":
				compiler.err(line, "show_title() needs the stage's title: title = \"Misty Lake\"; in class %s" % cls)
				return
			var lines := ["label", "title", "subtitle"]
			for k in lines.size():
				compiler.emit("STT %d | \"%s\"" % [k, compiler.text_setting(cls, lines[k])], line)
			compiler.emit("STS " + time, line)
		"wait_for_move":
			var top := compiler.new_label("moving")
			var done := compiler.new_label("done")
			compiler.emit("%s:\nJMP %s ($MOVING == 0)\nPAU 1\nJMP %s\n%s:" % [top, done, top, done], line)

# An ECL instruction with a list of arguments
static func ecl_call(start: Array, args: Array) -> String:
	return " ".join(PackedStringArray(start + args))

# The ECL of a library function: another one when it's given a Curve class
static func template_of(rule: Array, values: Dictionary) -> String:
	return rule[2] if values.get("curve") == "" else rule[1]

# Writes a library function's ECL. Lines starting with ?a|b need a or b
# given, with ?-a they need it not to be.
# before: text to put before each line
func write_template(template: String, values: Dictionary, args: Array, signature: String, line: int, before := "") -> void:
	for text in template.split("\n"):
		if text.begins_with("?"):
			var wanted := text.get_slice(" ", 0).substr(1).split("|")
			text = text.substr(text.find(" ") + 1)
			var given := bind_nodes(signature, args, line, "")
			if not Array(wanted).any(func(w): return not given.has(w.substr(1)) if w.begins_with("-") else given.has(w)):
				continue
		compiler.emit(before + text.format(values), line)

# What a laser can't do, among the movement settings its class has or it's given
func check_laser_moves(cls: String, method: String, node: Dictionary) -> void:
	for name in StgLibrary.NOT_FOR_LASERS[method]:
		if not compiler.get_setting(cls, name).is_empty() or node.args.any(func(a): return a.name == name):
			var what: String = { "bounces": "bounce", "wraps": "wrap around the field", "gravity": "fall", "turn": "turn that way", "acceleration": "accelerate" }[name]
			if method == "fire_beam":
				compiler.err(node.line, "a beam can't %s: use fire_laser%s" % [what, ", or spin=" if name == "turn" else ""])
			else:
				compiler.err(node.line, "a straight laser can't %s: use fire_curved_laser" % what)

# Rice.fire_ring(8, speed=2px, at=, color=): the bullet's setup first, if it
# isn't already set
func write_shot(cls: String, method: String, node: Dictionary) -> void:
	var line: int = node.line
	var rule: Array = StgLibrary.SHOTS[method]
	var fields := compiler.evaluator.given_fields(cls, line)
	if method in StgLibrary.LASERS and not compiler.class_fields(cls).is_empty():
		compiler.err(line, "a laser can't carry values: %s has fields" % cls)
	if method in StgLibrary.LASERS and str(compiler.find_method(cls, "main")).contains('"path": "move_along"'):
		compiler.err(line, "a laser can't follow a curve: %s does" % cls)
	if method in StgLibrary.LASERS:
		check_laser_moves(cls, method, node)
	if method in StgLibrary.LASERS and not compiler.get_setting(cls, "trail").is_empty():
		compiler.err(line, "a laser leaves no trail: %s has one" % cls)
	if method in StgLibrary.LASERS and not compiler.get_setting(cls, "hp").is_empty():
		compiler.err(line, "a laser can't be shot down: %s has an hp" % cls)
	var split := compiler.player_writer.split_settings(node.merged({ "args": compiler.evaluator.open_args(cls, node.args, line) }, true), rule[0], StgLibrary.BULLET_SETTINGS, fields)
	var at := {}
	if not split.at.is_empty():
		at = compiler.evaluator.eval_as("Point", split.at)
		compiler.need("Point", at, line, "at")
	var values := bind(rule[0], split.args, line, node.path)
	var setup := compiler.bullet_writer.bullet_ecl(cls, split.settings, line)   # last: a method called above may fire too
	if setup.text != compiler.style_now or not setup.c:
		compiler.emit(setup.text, line)
	compiler.style_now = setup.text if setup.c else ""
	if not at.is_empty():
		compiler.emit("SFR 1 %s %s" % [at.x, at.get("y", "0")], line)
	write_template(template_of(rule, values), values, split.args, rule[0], line)
	if not at.is_empty():
		compiler.emit("SFR 0", line)

# Arguments of one of the script's methods (find_method), in order
func method_args(name: String, found: Array, args: Array, line: int) -> Array:
	var params: Array = found[1].params
	var given := bind_nodes(", ".join(params.map(func(p): return "%s %s" % [p.type, p.name])), args, line, name)
	var list := []
	for p in params:
		var v: Dictionary
		if given.has(p.name):
			v = compiler.evaluator.eval_as(p.type, given[p.name])
		elif not p.default.is_empty():   # its value is written in the method's class
			var here := compiler.scope
			compiler.scope = compiler.class_scope(found[0]) if found[0] != "" else compiler.globals
			v = compiler.evaluator.eval_as(p.type, p.default)
			compiler.scope = here
		else:
			v = compiler.bad(line, "%s needs %s: %s" % [name, p.name, StgCompiler.wanted_text(p.type)])
		compiler.need(p.type, v, line, p.name)
		list.append(v.x)
	return list

# start(spiral), start(spiral(3px, turn=7deg)), start(Flower(petals=7)): a
# method or a pattern that runs at the same time
func write_start(node: Dictionary) -> void:
	var target := only_argument(node)
	var name: String = target.get("path", "").trim_prefix("this.")
	if compiler.in_event:
		compiler.err(node.line, "a bullet can't start a method")
		return
	if compiler.classes.has(name) and is_pattern(name):
		var call := read_pattern(name, target, node.line)
		var thread: String = call.label + "__thread"
		if not compiler.entries.has(thread):
			compiler.entries[thread] = thread
			compiler.queue.append(write_pattern_thread.bind(thread, call.label, call.args.size(), dialogue_start(name), node.line))
		compiler.emit(ecl_call(["TGO", thread], call.args), node.line)
		return
	var found := compiler.find_method(compiler.unit.cls, name)
	if found.is_empty():
		compiler.err(node.line, "start needs a method of this class, like start(This.spiral), or a pattern%s" % StgCompiler.did_you_mean(name, compiler.method_names(compiler.unit.cls) + pattern_names()))
		return
	if compiler.unit.kept > 0:
		compiler.err(node.line, "a pattern's methods share its fields, so they run one after the other: make %s a Pattern of its own to start it" % name)
		return
	compiler.emit(ecl_call(["TGO", compiler.thread_label(compiler.unit, name)], method_args(name, found, target.get("args", []), node.line)), node.line)

# Writes a pattern started on its own: run, then over
func write_pattern_thread(thread: String, label: String, params: int, dialogue: String, line: int) -> void:
	compiler.emit(thread + ":", line)
	if dialogue != "":
		compiler.emit(dialogue, line)
	compiler.emit(ecl_call(["CAL", label], range(params).map(func(i): return "$%d" % (StgCompiler.FIRST_LOCAL + i))), line)
	if dialogue != "":
		compiler.emit("DLG 0", line)
	compiler.emit("TEN", line)

# What starts a dialogue, "" for a pattern
func dialogue_start(cls: String) -> String:
	if compiler.classes[cls].kind != "Dialogue":
		return ""
	return "DLG 1" if compiler.setting_value(cls, "is_interactive").x != "0" else "DLG 2"

# run(Flower(petals=7)): goes on when the pattern is over
func write_run(node: Dictionary) -> void:
	var target := only_argument(node)
	var name: String = target.get("path", "")
	if not compiler.classes.has(name) or not is_pattern(name):
		var method := name.trim_prefix("this.")
		compiler.err(node.line, "run needs a pattern, like run(Flower())%s" % (": a method is just called, This.%s();" % method if not compiler.find_method(compiler.unit.cls, method).is_empty() else StgCompiler.did_you_mean(name, pattern_names())))
		return
	var call := read_pattern(name, target, node.line)
	var starts: bool = compiler.classes[name].kind == "Dialogue" and compiler.classes[compiler.unit.cls].kind != "Dialogue"   # not a part of another one
	if starts and compiler.in_event:
		compiler.err(node.line, "a bullet can't start a dialogue")
	if starts:
		compiler.emit(dialogue_start(name), node.line)
	compiler.emit(ecl_call(["CAL", call.label], call.args), node.line)
	if starts:
		compiler.emit("DLG 0", node.line)
	compiler.style_now = ""

# Test for a class that run() takes: a Pattern or a Dialogue
func is_pattern(cls: String) -> bool:
	return compiler.classes[cls].kind in StgLibrary.PATTERNS

# The classes that extend Pattern (or Dialogue)
func pattern_names() -> Array:
	return compiler.classes.keys().filter(func(c): return is_pattern(c))

# Flower(petals=7): { label, args (the values that change during the game) }
func read_pattern(cls: String, target: Dictionary, line: int) -> Dictionary:
	var types := {}
	var fields := compiler.evaluator.given_fields(cls, line)
	for name in fields:
		types[name] = compiler.var_type(fields[name].type, fields[name].line)
	var given := []
	var args := []
	var nodes := bind_nodes(", ".join(types.keys().map(func(n): return "%s %s" % [types[n], n])), compiler.evaluator.open_args(cls, target.get("args", []), line), line, cls)
	for name in nodes:
		var v := compiler.evaluator.eval_as(types[name], nodes[name])
		compiler.need(types[name], v, line, name)
		given.append({ "name": fields[name].name, "x": v.x if v.c else "$%d" % args.size() })
		if not v.c:
			args.append(v.x)
	if args.size() > StgCompiler.MAX_PARAMS:
		compiler.err(line, "%d values that change during the game: %d at most" % [args.size(), StgCompiler.MAX_PARAMS])
		return { "label": compiler.pattern_label(cls, []), "args": [] }
	return { "label": compiler.pattern_label(cls, given), "args": args }

# print("phase", phase): texts and values, shown in the card tester
func write_print(node: Dictionary) -> void:
	var text := PackedStringArray()
	var values := []
	for a in node.args:
		if a.value.get("n") == "text":
			if a.value.t.contains("#"):
				compiler.err(node.line, "a text can't contain #")
			text.append(a.value.t)
			continue
		var v := compiler.evaluator.eval(a.value)
		if v.t in StgCompiler.OBJECT_TYPES or v.t in ["class", "place", "text", "Sprite"]:
			compiler.err(node.line, "a %s can't be printed" % v.t)
			return
		if a.name != "":
			text.append(a.name + " =")
		if v.t == "Point":
			text.append("({%d:Length}, {%d:Length})" % [values.size(), values.size() + 1])
			values.append_array([v.x, v.y])
		else:
			var type: String = v.t.get_slice(":", 0)
			if compiler.enums.has(type):   # print_value writes their names
				type += "=" + ",".join(compiler.enums[type].values)
			text.append("{%d:%s}" % [values.size(), type])
			values.append(v.x)
	if values.size() > EclActions.PRINT_VALUES:
		compiler.err(node.line, "print shows %d values at most (a point is two)" % EclActions.PRINT_VALUES)
		return
	compiler.emit("%s | %s" % [ecl_call(["PRT"], values), " ".join(text)], node.line)

# What a call is about: its first argument, a name or a call ({} if it isn't one)
func only_argument(node: Dictionary) -> Dictionary:
	if node.args.is_empty() or node.args[0].name != "" or not node.args[0].value.get("n") in ["name", "call"]:
		return {}
	if node.path == "start" and node.args.size() > 1:
		compiler.err(node.line, "the values go to the method: start(%s(...))" % node.args[0].value.path)
	return node.args[0].value

# spawn(Fairy(turn=3deg), at=(60px, -16px)), summon(...). Gives back the type
# of who comes ("?" after an error)
func write_spawn(node: Dictionary) -> String:
	var line: int = node.line
	var who := only_argument(node)
	var cls: String = who.get("path", "")
	if not compiler.classes.has(cls) or not compiler.classes[cls].kind in StgLibrary.ENEMY_KINDS + StgLibrary.ATTACKS:
		compiler.err(line, "%s needs a class that extends Enemy or Boss, like %s(Fairy, at=(60px, -16px))%s" % [node.path, node.path, StgCompiler.did_you_mean(cls, compiler.classes.keys())])
		return "?"
	var is_boss: bool = not compiler.classes[cls].kind in StgLibrary.THINGS
	compiler.attack_writer.check_fought_alone(cls, line)
	if is_boss and node.path == "summon":
		compiler.err(line, "a boss can't be summoned: use spawn")
		return "?"
	var place := "$CX -8192"   # a boss comes from above the field
	var nodes := bind_nodes("class who, Point at", node.args, line, node.path)
	if nodes.has("at"):
		var at := compiler.evaluator.eval_as("Point", nodes.at)
		compiler.need("Point", at, line, "at")
		place = "%s %s" % [at.x, at.get("y", "0")]
	elif not is_boss:
		compiler.err(line, "%s needs at: %s" % [node.path, StgCompiler.wanted_text("Point")])

	var values := spawn_values(cls, who.get("args", []), line)
	var label := compiler.entry_label(cls, values.given)
	if node.path == "summon":
		compiler.emit(ecl_call(["ENM", place, values.hp, label], values.params), line)
	else:
		compiler.emit(ecl_call(["EBS" if is_boss else "ESP", label, place, values.hp], values.params), line)
	return "Enemy" if compiler.classes[cls].kind in StgLibrary.ATTACKS else compiler.enemy_type(cls)

# The values given to a class that comes in, Fairy(turn=3deg): its settings by
# name, its fields also in order (the ones that can be used here). { hp, given (see entry_label), params }
func spawn_values(cls: String, args: Array, line: int) -> Dictionary:
	var kind: String = compiler.classes[cls].kind
	var types := {}
	var fields := compiler.evaluator.given_fields(cls, line)
	for name in fields:
		types[name] = compiler.var_type(fields[name].type, fields[name].line)
	var order := types.keys()
	for p in StgLibrary.signature(StgLibrary.CLASSES[kind]):
		types[p.name] = p.type
	var hp: String = "1000" if not kind in StgLibrary.THINGS else ("0" if kind == "Item" else compiler.setting_value(cls, "hp").x)
	var given := []
	var params := []
	var next := 0
	for a in compiler.evaluator.open_args(cls, args, line):
		var name: String = a.name
		if name == "":
			if next >= order.size():
				compiler.err(line, "%s has %d field(s)" % [cls, order.size()])
				break
			name = order[next]
			next += 1
		if not types.has(name):
			compiler.err(line, "%s has no field or setting %s%s" % [cls, name, StgCompiler.did_you_mean(name, types.keys())])
			continue
		if kind in StgLibrary.ATTACKS or name == "position":
			compiler.err(line, "%s can't be given here: make a class that extends %s" % [name, cls])
			continue
		var v := compiler.evaluator.eval_as(types[name], a.value)
		compiler.need(types[name], v, line, name)
		if name == "hp":
			hp = v.x
		elif v.c or v.t == "text":
			given.append({ "name": fields[name].name if fields.has(name) else name, "x": v.x })
		else:
			given.append({ "name": fields[name].name if fields.has(name) else name, "x": "$%d" % params.size() })
			params.append(v.x)
	if params.size() > StgCompiler.MAX_PARAMS:
		compiler.err(line, "%d values that change during the game: %d at most" % [params.size(), StgCompiler.MAX_PARAMS])
	return { "hp": hp, "given": given, "params": params }

# load_map(Cave, start=(0px, 0px)): its text, then what each letter is. The
# ECL's letters are A, B, C... in the order they're found
func write_map(node: Dictionary) -> void:
	var line: int = node.line
	var nodes := bind_nodes("class map, Point start", node.args, line, node.path)
	var cls: String = nodes.get("map", {}).get("path", "")
	if not compiler.classes.has(cls) or compiler.classes[cls].kind != "Map":
		compiler.err(line, "load_map needs a class that extends Map%s" % StgCompiler.did_you_mean(cls, compiler.classes.keys()))
		return
	var start := compiler.evaluator.eval_as("Point", nodes.start) if nodes.has("start") else { "t": "Point", "x": "0", "y": "0" }
	compiler.need("Point", start, line, "start")
	var given := compiler.get_setting(cls, "rows")
	if given.is_empty() or given.value.get("n") != "list" or given.value.items.is_empty() or given.value.items.any(func(i): return i.get("n") != "text"):
		compiler.err(compiler.classes[cls].line, "a map needs its rows, as texts: rows = [\"####\", \"#..#\"];")
		return
	var letters := ""
	var rows := PackedStringArray()
	for item in given.value.items:
		var row := ""
		for letter in item.t:
			if letter in [".", " "]:
				row += "."
				continue
			if not letters.contains(letter):
				letters += letter
			row += char(TerrainState.FIRST_LETTER + letters.find(letter))
		rows.append(row)
	if Array(rows).any(func(r): return r.length() != rows[0].length()):
		compiler.err(given.line, "the rows of a map all have the same length: fill them with . for empty squares")
		return
	if letters.length() > TerrainState.MAX_LETTERS:
		compiler.err(given.line, "a map has %d different letters at most" % TerrainState.MAX_LETTERS)
		return
	compiler.emit("TMP %s %s %s %s | %s" % [compiler.setting_value(cls, "tile").x, compiler.setting_value(cls, "bullets").x, start.x, start.get("y", "0"), "/".join(rows)], line)
	for k in letters.length():
		if letters[k] == "#":
			compiler.emit("TLW %d %s" % [k, compiler.setting_value(cls, "wall").x], line)
			continue
		var is_what := compiler.get_setting(cls, letters[k])
		if is_what.is_empty():
			compiler.err(given.line, "the map has a letter %s: say what it is, like %s = Fairy; (or %s = Surface.BRICK_WALL; for a wall)" % [letters[k], letters[k], letters[k]])
			continue
		var who: String = is_what.value.get("path", "")
		if compiler.classes.has(who) and compiler.classes[who].kind in StgLibrary.THINGS:
			var values := spawn_values(who, is_what.value.get("args", []), is_what.line)
			if not values.params.is_empty():
				compiler.err(is_what.line, "what's on a map can only be given values that don't change")
			compiler.emit("TLE %s %d %s" % [compiler.entry_label(who, values.given), k, values.hp], line)
		else:
			var v := compiler.evaluator.eval(is_what.value)
			compiler.need("Surface", v, is_what.line, letters[k])
			compiler.emit("TLW %d %s" % [k, v.x], line)

# Knife.all.freeze(60f), Knife.all.aim_at_player(speed=3px): the bullets
# already fired of a class, and of the classes that extend it. left.freeze(60f):
# the bullets fired into a Group. who: the class or the Group
func write_group_call(who: String, method: String, node: Dictionary) -> void:
	var line: int = node.line
	var rule: Array
	if method == "move_along":
		compiler.err(line, "move_along is for a bullet's main")
		return
	if method == "vanish":
		compiler.err(line, "to remove bullets already fired: %s" % node.path.trim_suffix("vanish") + "clear()")
		return
	if StgLibrary.GROUP_METHODS.has(method):
		rule = StgLibrary.GROUP_METHODS[method]
	elif StgLibrary.STEPS.has(method):
		rule = [StgLibrary.STEPS[method][0], "XSQ {group} " + StgLibrary.STEPS[method][1]]
	else:
		compiler.err(line, "%s has no %s()%s" % [node.path.trim_suffix("." + method), method, StgCompiler.did_you_mean(method, StgLibrary.GROUP_METHODS.keys() + StgLibrary.STEPS.keys())])
		return
	if method == "clear" and has_area(node):
		clear_area(group_numbers(who, line), node)
		return
	var values := bind(rule[0], node.args, line, node.path)
	for number in group_numbers(who, line):
		values["group"] = str(number)
		compiler.emit(rule[1].format(values), line)

# The numbers in ECL of the bullets of a class (or a Group): its own, and those
# of the classes that extend it
func group_numbers(who: String, line: int) -> Array:
	var numbers := []
	var group: String = compiler.find_name(who).v.x if is_group(who) else ""
	if group == "":
		numbers = compiler.groups.keys().filter(func(c): return who in compiler.parents(c)).map(func(c): return compiler.groups[c])
	for tag in compiler.tagged:
		var cls: String = tag.get_slice(" ", 0)
		if tag.get_slice(" ", 1) == group or (group == "" and who in compiler.parents(cls)):
			numbers.append(compiler.group_number(cls, tag.get_slice(" ", 1), line))
	if numbers.is_empty() and group != "":
		compiler.empty_groups[who] = line
	return numbers

# [the groups] a clear is for, [] if `path` isn't a clear
func cleared_groups(path: String, line: int) -> Array:
	if path == "clear_bullets" and called_method(path).is_empty():
		return [["-1"]]
	var who := path.trim_suffix(".clear")
	if who == path:
		return []
	if is_group(who):
		return [group_numbers(who, line)]
	who = who.trim_suffix(".all")
	if who + ".all.clear" == path and compiler.classes.has(who) and compiler.classes[who].kind == "Bullet":
		return [group_numbers(who, line)]
	return []

# Test for a clear of a part of the field: clear_bullets(radius=60px, at=Player)
func has_area(node: Dictionary) -> bool:
	var given := bind_nodes(StgLibrary.CLEAR, node.args, node.line, node.path)
	return ["radius", "size", "angle", "at"].any(func(name): return given.has(name))

# Removes bullets, and gives how many: clear_bullets, Rice.all.clear and the
# clear of a Group. groups: their numbers in ECL
func clear_area(groups: Array, node: Dictionary) -> String:
	var line: int = node.line
	var given := bind_nodes(StgLibrary.CLEAR, node.args, line, node.path)
	var values := {}
	for param in StgLibrary.signature(StgLibrary.CLEAR):
		if given.has(param.name):
			values[param.name] = compiler.evaluator.eval_as(param.type, given[param.name])
			compiler.need(param.type, values[param.name], line, param.name)
			if values[param.name].t == "?":
				return "0"
	var fade: String = values.fade.x if values.has("fade") else "0"
	var call := "clear_group(%s, " + fade + ")"
	if values.has("radius") or values.has("size"):
		if values.has("radius") and values.has("size"):
			compiler.err(line, "%s takes a radius (a circle) or a size (a box), not both" % node.path)
		if values.has("angle") and values.has("radius"):
			compiler.err(line, "a circle has no angle: size=(80px, 40px) makes a box")
		if not values.has("at"):
			compiler.err(line, "%s needs the place of its middle: at=Player" % node.path)
			return "0"
		var place := "%s, %s, %s" % [fade, values.at.x, values.at.get("y", "0")]
		if values.has("radius"):
			call = "clear_circle(%s, " + "%s, %s)" % [place, values.radius.x]
		else:
			call = "clear_box(%s, " + "%s, %s, %s, %s)" % [place, values.size.x, values.size.get("y", "0"), values.angle.x if values.has("angle") else "0"]
	elif values.has("at") or values.has("angle"):
		compiler.err(line, "%s needs a radius or a size to clear a part of the field: radius=60px" % node.path)
	if groups.is_empty():
		return "0"
	var removed := compiler.new_temp(line)
	compiler.emit("%s = %s" % [removed, " + ".join(groups.map(func(g): return call % str(g)))], line)
	return removed

# Test for the name of a Group
func is_group(name: String) -> bool:
	var entry := compiler.find_name(name)
	return entry.get("k") == "value" and entry.v.t == "Group"

# Matches arguments to a signature: name -> expression (only the given ones)
func bind_nodes(signature: String, args: Array, line: int, what: String) -> Dictionary:
	var params := StgLibrary.signature(signature)
	var given := {}
	var next := 0
	for a in args:
		var name: String = a.name
		if name == "":
			while next < params.size() and given.has(params[next].name):
				next += 1
			if next >= params.size():
				compiler.err(line, "%s takes %d value(s) at most" % [what, params.size()])
				break
			name = params[next].name
		elif not params.any(func(p): return p.name == name):
			compiler.err(line, "%s has no %s=%s" % [what, name, StgCompiler.did_you_mean(name, params.map(func(p): return p.name))])
			continue
		if given.has(name):
			compiler.err(line, "%s is given twice to %s" % [name, what])
		given[name] = a.value
	return given

# Same, as ECL text, checked, with the defaults: name -> ECL
func bind(signature: String, args: Array, line: int, what: String) -> Dictionary:
	var given := bind_nodes(signature, args, line, what)
	var values := {}
	for p in StgLibrary.signature(signature):
		if not given.has(p.name):
			values[p.name] = p.default
			if p.default == "":
				compiler.err(line, "%s needs %s: %s" % [what, p.name, StgCompiler.wanted_text(p.type)])
				values[p.name] = "0"
			continue
		var v := compiler.evaluator.eval_as(p.type, given[p.name])
		compiler.need(p.type, v, line, p.name)
		match v.t:
			"Point": values[p.name] = "%s %s" % [v.x, v.y]
			"Bezier": values[p.name] = compiler.bullet_writer.curve_ecl(v, what.ends_with("move_along"), line)
			"Text" when p.type == "text":
				if not what.get_slice(".", what.get_slice_count(".") - 1) in ["say", "draw_text"]:
					compiler.err(line, "%s needs its %s in quotes, not in a variable" % [what, p.name])
				values[p.name] = compiler.evaluator.text_in_ecl(v, line)
			"Curve":   # template_of
				compiler.emit(compiler.bullet_writer.shape_ecl(v, line), line)
				values[p.name] = ""
			_: values[p.name] = v.x
	return values

# ---------------------------------------------------------------------------
# Formations: spawn_row(Fairy, 6, from=..., to=..., every=18f)
# ---------------------------------------------------------------------------

# Writes a loop of spawn or summon
func write_formation(node: Dictionary) -> void:
	var line: int = node.line
	var given := bind_nodes(StgLibrary.FORMATIONS[node.path], node.args, line, node.path)
	var verb: String = node.path.get_slice("_", 0)
	var is_row: bool = node.path.ends_with("_row")
	for needed in ["who", "amount"] + (["from", "to"] if is_row else ["radius"]):
		if not given.has(needed):
			compiler.err(line, "%s needs %s" % [node.path, needed])
			return
	compiler.scope = { "names": {}, "up": compiler.scope }
	# Read once, before the loop
	var amount := keep_value(node.path, "amount", "int", given.amount, line)
	var number := "$%d" % compiler.declare_local("(number)", "int", line)
	var place := {}
	if is_row:
		var from := compiler.evaluator.eval_as("Point", given.from)
		compiler.need("Point", from, line, "from")
		from = keep_point(from, "(from)", line)
		var to := compiler.evaluator.eval_as("Point", given.to)
		compiler.need("Point", to, line, "to")
		to = keep_point(to, "(to)", line)
		for axis in ["x", "y"]:
			place[axis] = "(%s + (%s - %s) * %s / max(%s - 1, 1))" % [from[axis], to[axis], from[axis], number, amount]
	else:
		var center := { "x": "$SELFX", "y": "$SELFY" }
		if given.has("at"):
			center = compiler.evaluator.eval_as("Point", given.at)
			compiler.need("Point", center, line, "at")
			center = keep_point(center, "(at)", line)
		var radius := keep_value(node.path, "radius", "Length", given.radius, line)
		var start := keep_value(node.path, "start_angle", "Angle", given.start_angle, line) if given.has("start_angle") else "0"
		var turn := "%s + %s * %d / max(%s, 1)" % [start, number, GameBoard.ANGLE_UNIT, amount]
		place = { "x": "(%s + cos(%s, %s))" % [center.x, turn, radius], "y": "(%s + sin(%s, %s))" % [center.get("y", "0"), turn, radius] }
	var at := { "n": "ecl", "v": { "t": "Point", "x": place.x, "y": place.y, "c": false }, "line": line }
	var body := [{ "n": "call", "path": verb, "args": [{ "name": "", "value": given.who }, { "name": "at", "value": at }], "line": line }]
	if given.has("into"):
		var list := compiler.evaluator.find_list_entry(given.into.get("path", ""))
		if list.get("k") != "array" or not StgCompiler.is_enemy(list.type):
			compiler.err(line, "into needs a list of enemies, like Fairy[] fairies;")
		else:
			var new := { "n": "ecl", "v": { "t": compiler.enemy_type(given.who.get("path", "")), "x": "$NEW", "c": false }, "line": line }
			body.append({ "n": "call", "path": given.into.path + ".add", "args": [{ "name": "", "value": new }], "line": line })
	var i := { "n": "name", "path": "(number)", "line": line }
	var how_many := { "n": "ecl", "v": { "t": "int", "x": amount, "c": false }, "line": line }
	if given.has("every"):   # between two of them
		var more := { "n": "binary", "op": "<", "line": line, "b": how_many, "a": { "n": "ecl", "v": { "t": "int", "x": "(%s + 1)" % number, "c": false }, "line": line } }
		body.append({ "n": "if", "test": more, "other": [], "line": line, "body": [{ "n": "call", "path": "wait", "args": [{ "name": "", "value": given.every }], "line": line }] })
	compiler.emit("%s = 0" % number, line)
	compiler.write_loop({ "n": "for", "line": line, "first": {}, "body": body,
		"test": { "n": "binary", "op": "<", "a": i, "b": how_many, "line": line },
		"step": { "n": "assign", "path": "(number)", "op": "+=", "value": { "n": "one", "line": line }, "line": line } })
	compiler.close_scope()

# An argument read once: a constant as it is, or in a variable
func keep_value(what: String, name: String, type: String, node: Dictionary, line: int) -> String:
	var v := compiler.evaluator.eval(node)
	compiler.need(type, v, line, "%s of %s" % [name, what])
	return keep_ecl(v.x, v.c, type, "(%s)" % name, line)

func keep_point(v: Dictionary, name: String, line: int) -> Dictionary:
	return { "x": keep_ecl(v.x, v.c, "Length", name + ".x", line), "y": keep_ecl(v.get("y", "0"), v.c, "Length", name + ".y", line) }

func keep_ecl(x: String, constant: bool, type: String, name: String, line: int) -> String:
	if constant:
		return x
	var slot := compiler.declare_local(name, type, line)
	compiler.emit("$%d = %s" % [slot, x], line)
	return "$%d" % slot

# move_along(Rose(), 2s), in a bullet's main
func follow_ecl(node: Dictionary) -> String:
	var line: int = node.line
	var given := bind_nodes(StgLibrary.STEPS.move_along[0], node.args, line, "move_along")
	if not given.has("curve") or not given.has("time"):
		compiler.err(line, "move_along needs a curve and a time, like move_along(Rose(), 2s)")
		return "BRS"
	var curve := compiler.evaluator.eval(given.curve)
	compiler.need("Curve", curve, line, "curve")
	var time := compiler.evaluator.eval(given.time)
	compiler.need("Frames", time, line, "time")
	if curve.t == "Bezier":
		return "BFZ %s %s" % [time.x, compiler.bullet_writer.curve_ecl(curve, false, line)]
	return "BFL %s %s" % [time.x, compiler.bullet_writer.shape_ecl(curve, line).trim_prefix("CRV ")] if curve.t == "Curve" else "BRS"
