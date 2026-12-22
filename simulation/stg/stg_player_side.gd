extends RefCounted
class_name StgPlayerSide

# ---------------------------------------------------------------------------
# Writes the player's side: shot types and bombs, as PlayerScript text (a part
# of StgCompiler).
# ---------------------------------------------------------------------------

var compiler: StgCompiler:   # weakly: it holds this part
	get:
		return compiler_ref.get_ref()
var compiler_ref: WeakRef

func _init(p_compiler: StgCompiler) -> void:
	compiler_ref = weakref(p_compiler)

# ---------------------------------------------------------------------------
# Shot types and bombs
# ---------------------------------------------------------------------------

# Writes a ShotType or a Bomb. A bomb's on_end goes after its main, at
# PlayerScript.END_LABEL: the engine runs it when the bomb is over
func write_player_script(cls: String) -> void:
	var line: int = compiler.classes[cls].line
	var u := compiler.make_unit(cls, cls)
	compiler.begin_routine(u, cls, u.scope, "JMP __finish")
	compiler.free_slots = range(u.slots, PlayerScript.LOCAL_VARS)
	compiler.write_fields(u)
	for name in ["main", "on_end"]:
		var found := compiler.find_method(cls, name)
		if found.is_empty():
			if name == "main":
				compiler.err(line, "%s needs a void main() { }" % cls)
			continue
		if name == "on_end":
			compiler.emit("JMP __finish\n%s:" % PlayerScript.END_LABEL, line)
			compiler.style_now = ""
			compiler.at_bomb_end = true
		compiler.owner = found[0]
		compiler.write_block(found[1].body)
	compiler.emit("__finish:", line)

# Copies a method where it's called (player scripts have no calls).
# results: the variables for the value it gives back
func write_inline(found: Array, name: String, node: Dictionary, results := []) -> void:
	var id := "%s.%s" % [found[0], name]
	if id in compiler.inlined:
		compiler.err(node.line, "%s calls itself: a shot or a bomb can't do that" % name)
		return
	var values := compiler.call_writer.method_args(name, found, node.args, node.line)
	var done := compiler.new_label("return")
	var before := [compiler.scope, compiler.owner, compiler.ending, compiler.loops, compiler.returns, compiler.result_slots]
	compiler.scope = { "names": {}, "up": compiler.unit.scope if found[0] != "" else compiler.unit.function_scope }
	compiler.owner = found[0]
	compiler.ending = "JMP " + done
	compiler.loops = []
	compiler.returns = "" if found[1].type == "void" else found[1].type
	compiler.result_slots = results
	compiler.check_returns(name, found[1])
	compiler.inlined.append(id)
	for i in found[1].params.size():
		var p: Dictionary = found[1].params[i]
		compiler.emit("$%d = %s" % [compiler.declare_local(p.name, p.type, node.line), values[i]], node.line)
	compiler.write_block(found[1].body)
	compiler.emit(done + ":", node.line)
	compiler.close_scope()
	compiler.inlined.pop_back()
	compiler.scope = before[0]
	compiler.owner = before[1]
	compiler.ending = before[2]
	compiler.loops = before[3]
	compiler.returns = before[4]
	compiler.result_slots = before[5]
	compiler.style_now = ""

# YinYangOrb.fire(angle, speed=, at=Player + (0px, -16px)): the shot's
# settings first, if they aren't already set, then the shot
func write_player_shot(cls: String, node: Dictionary) -> void:
	var line: int = node.line
	var split := split_settings(node, StgLibrary.PLAYER_FIRE, StgLibrary.SHOT_SETTINGS)
	var values := compiler.call_writer.bind(StgLibrary.PLAYER_FIRE, split.args, line, node.path)
	var settings := class_settings(cls, split.settings, line)
	if settings.values.sprite == "":
		compiler.err(line, "%s needs a sprite: sprite = Sprite.NEEDLE;" % cls)
	settings.values.walls = str(ECLNames.Walls.get(settings.values.walls, settings.values.walls))   # LEFT is an angle in a player script
	var setup := PackedStringArray()
	for rule in StgLibrary.SHOT_TOOLS:
		var name: String = rule[0][0]
		if compiler.side == StgCompiler.Side.SHOT and name in StgLibrary.BOMB_SETTINGS:
			if settings.given.has(name):
				compiler.err(line, "%s is for the shots of a bomb" % name)
			continue
		if rule[0].any(func(n): return compiler.setting_names.has(n)):
			setup.append(rule[1].format(settings.values))
	var at := { "t": "place", "base": "", "x": "0", "y": "0" }
	if not split.at.is_empty():
		at = compiler.evaluator.eval(split.at)
		compiler.need("place", at, line, "at")
		if at.t != "place":
			return
	var text := "\n".join(setup)
	if text != "" and (text != compiler.style_now or not settings.c):
		compiler.emit(text, line)
	compiler.style_now = text if settings.c else ""
	var s: Dictionary = settings.values
	compiler.emit(StgCalls.ecl_call(["SHT"] if at.base == "" else ["SHO", at.base], [s.sprite, at.x, at.y, values.angle, values.speed, s.damage, s.hitbox]), line)

# Splits a shot's arguments: its own (signature), the settings of its class
# it changes, and at=. fields: the fields of its class (given_fields)
func split_settings(node: Dictionary, signature: String, settings: String, fields := {}) -> Dictionary:
	var own := StgLibrary.signature(signature).map(func(p): return p.name)
	var changed := StgLibrary.signature(settings).map(func(p): return p.name) + fields.keys()
	var split := { "args": [], "settings": {}, "at": {} }
	for a in node.args:
		if a.name == "" or a.name in own:
			split.args.append(a)
		elif a.name == "at":
			split.at = a.value
		elif a.name in changed:
			split.settings[fields[a.name].name if fields.has(a.name) else a.name] = { "value": a.value, "line": node.line, "scope": compiler.scope }
		else:
			compiler.err(node.line, "%s has no %s=%s" % [node.path, a.name, StgCompiler.did_you_mean(a.name, own + changed + ["at"])])
	return split

# The settings of a class as ECL, some of them changed: { values, given, c }.
# given: the ones that aren't the default. fields: a bullet's (bullet_fields)
func class_settings(cls: String, changed: Dictionary, line: int, fields := {}) -> Dictionary:
	var values := {}
	var given := {}
	var constant := true
	var here := compiler.scope
	for p in StgLibrary.signature(StgLibrary.CLASSES[compiler.classes[cls].kind]):
		values[p.name] = p.default
		var found: Dictionary = changed.get(p.name, compiler.get_setting(cls, p.name))
		if found.is_empty():
			continue
		if p.type == "Bullet":   # trail = Spark
			values[p.name] = compiler.bullet_writer.trail_label(cls, found.value, line if found.has("scope") else found.line)
			if values[p.name] != "":
				given[p.name] = true
			continue
		compiler.scope = found.scope if found.has("scope") else { "names": fields, "up": compiler.class_scope(found.cls) }
		var v := compiler.evaluator.eval(found.value)
		compiler.scope = here
		compiler.need(p.type, v, line if found.has("scope") else found.line, p.name)
		values[p.name] = v.x
		given[p.name] = true
		constant = constant and v.c
	return { "values": values, "given": given, "c": constant }
