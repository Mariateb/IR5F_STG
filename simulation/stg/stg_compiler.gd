extends RefCounted
class_name StgCompiler

# ---------------------------------------------------------------------------
# Compiles an .ir5f script to what the engine runs. Cards, enemies and stages
# become ECL text, compiled by ECLParser; a shot type and its bomb become
# PlayerScript text. To see it: tools/stg_to_ecl.gd.
#
#   StgParser    text -> tree
#   StgLibrary   every built-in class, setting, name and function
#   StgWarnings  what's allowed, but probably a mistake
#   StgThis, StgVisibility   This., and who can use a class's members
#   StgStructs   structs -> their values
#   this file    the classes, their methods and their statements; and its parts:
#   StgExpressions   the type and the ECL text of expressions, the lists
#   StgCalls         calls: functions, methods, spawning, orders, formations
#   StgBullets       the setup and the steps of a Bullet class
#   StgAttacks       a boss's attacks, one after the other, or a team's
#   StgPlayerSide    shot types and bombs
#
# Classes only exist here. The class of everything is known while compiling,
# so each class gets its own copy of the methods it inherits, where a call
# goes straight to the right method: BigFairy's copy of Fairy.main calls
# BigFairy.attack. A copy is a "unit": a class, its labels' prefix and its
# fields. (A bullet's main isn't run: it's read as a list of steps.)
#
# A value, while compiling, is a dictionary:
#   t     its type (StgLibrary), "?" after an error (fits anything)
#   x     its ECL text (y: the second number of a point)
#   c     true if it never changes (known now)
#   zero  true for a plain 0, which needs no unit
#   base  places only (player scripts): "" from the player, "$0" from option $0
# Curves keep their "points" with the scope they were written in.
# An enemy in a variable is its number (EnemyState.enemy_number); its type is
# "Enemy", or "Enemy:Puppet" when its class is known ("Entity", "Entity:Door"
# for what isn't an enemy; an Entity variable holds both). A laser is its number too
# (LaserState.laser_number).
#
# An expression can need instructions of its own (calling a method that gives
# back a value, summon): eval writes them right away, before the instruction
# that uses the value, which waits in a variable of its own (new_temp).
#
# Where things live: an enemy's fields in $0-$31 (a boss's, then its attack's),
# a method's parameters and variables in $32-$63 (CAL saves them, so each
# method has all 32). In player scripts everything shares $0-$31, and a
# method is copied where it's called.
#
# A pattern (class Flower : Pattern) runs in the thread of whoever runs it: its
# fields are the first variables of that thread, shared by its methods (CAK).
# A Curve is a pattern that only computes: its get_point runs on its own, for
# each point the engine needs (CRV), so it can't read or change the game.
#
# A Dialogue is a pattern whose say() waits for the shoot key: run() writes it
# between DLG 1 and DLG 0.
#
# A pattern is written again for each attack that runs it (this.hp, end_attack... are
# that attack's).
#
# A pack's names are Petals__Flower in here: its own files say Flower, the
# others Petals.Flower (read_pack, rename_tokens).
#
# Lines: file number k of the script (the files it uses) counts from
# k * LINES_PER_FILE, so a line number alone says which file it's in.
# ---------------------------------------------------------------------------

const LINES_PER_FILE := 100000
const FIRST_LOCAL := EnemyState.SHARED_VARS
const MAX_PARAMS := 4
const OP_WORDS := { "+": "add", "-": "subtract", "*": "multiply", "/": "divide", "%": "take the remainder of" }
const PACKS_DIR := AssetList.PACKS_DIR
const OBJECT_TYPES := ["Bezier", "Curve", "Group"]   # made once, never change
const MAX_LIST := 64                # values in a list
# Functions with their own code here, besides StgLibrary's
const SPECIAL := ["spawn", "summon", "run", "start", "print", "wait_until", "wait_for_move", "spawn_row", "spawn_ring", "summon_row", "summon_ring", "stop_other_tasks", "end_attack", "send", "wait_for_message", "wait_for_beat", "section", "show_title", "load_map", "restart_from", "go_to", "keep_value"]
const KEPT_AREAS := ["attract", "attract_bullets", "place_zone", "show_warning", "show_warning_line"]   # an attack that uses one of these removes them at its end
const SPECIAL_MATH := ["offset", "angle_to", "distance_to", "random_from", "get_kept_value", "level_point", "find_nearest", "find_all", "count_enemies", "count_bullets"]
const MAX_KINDS := 31                # classes that can be looked for, one bit each
const MOVES_WITH_WAIT := ["move_to", "move_along", "move_randomly"]   # they take wait=true
const TURNS_WITH_WAIT := ["curve", "accelerate", "home"]              # these too, when they have a time
enum Side { ENEMY, SHOT, BOMB }      # what is being compiled

static var shows_warnings := true    # false: the warnings stay in `warnings` (tests)

var quiet := false                   # keeps the errors in `errors` only (tests)
var errors := PackedStringArray()
var warnings := PackedStringArray()  # shown when there are no errors (StgWarnings)
var out := PackedStringArray()       # the result, line by line
var ecl_lines := PackedInt32Array()  # the .ir5f line of each line of it, with its file

var files := PackedStringArray()     # this script, then the files it uses
var silenced := {}     # line -> the warnings its // ok: names, and file number -> the ones of the whole file
var silenced_in_file := {}
var unused := {}       # classes, structs, enums... that nothing names -> line (StgWarnings)
var classes := {}      # name -> { name, parent, kind, settings, fields, methods, line, last_line }
var visibility := StgVisibility.new(classes, pack_at)   # who can use their members
var functions := {}    # methods outside the classes: name -> method
var enums := {}        # enum -> { values: its names, in order, line }
var packs := {}        # pack -> { prefix, names (of what it declares) -> true if it's pack_private }
var scopes := {}       # class -> its constants
var globals := { "names": {}, "up": null }
var setting_names := {}   # every name= in the script (see StgLibrary.STYLE_KEPT)
var groups := {}       # Bullet class -> its group (only the ones named with .all)
var tagged := []       # "Knife left@12": a class fired into a Group. Each has its number in ECL, after those of `groups`
var more_tagged := false     # one was found while writing: the script is compiled again, knowing it
var searched := {}           # classes looked for (find_nearest(Fairy)) -> their bit (EKI)
var sent := {}               # messages sent -> line, and the ones waited for
var awaited := {}
var sections := {}           # section() names -> line, and the ones restart_from goes to
var restarts := {}
var changed_lists := {}      # names of the lists that are changed somewhere
var list_count := 0          # lists that can change, so far (see declare_array)
var uses_areas := false      # something of KEPT_AREAS is there
var method_now := ""         # the method being written
var uses_walls := false      # place_wall
var uses_slow_motion := false   # set_game_speed
var tests_kinds := false     # left.start(...), left is Fairy: the enemies say their class (ECN)
var interfaces := {}         # name -> its node (StgContracts)
var uses_player_effects := false   # Player.push...
var bullets_have_hp := false # hp= is given to a Bullet class, or maybe to a shot
var empty_groups := {}       # Groups told to do something, with no bullet fired into them so far -> line
var trails := {}             # labels of the trails already written
var touched := {}            # classes used as a touch_class -> line
var units := {}        # class -> its unit
var entries := {}      # a class and its given values -> label (spawn)
var queue: Array[Callable] = []   # code left to write: methods, entries, bars...
var hooks := []        # on_hp, on_phase... blocks left to write
var label_count := 0
var texts := {}       # number -> the texts kept in variables (TXT)
var uses_clock := false
var sprites := []      # player scripts: the character's sprite names ([] = not checked)

# While writing a method
var side := Side.ENEMY
var unit := {}                # the class it's written for
var owner := ""               # the class it was declared in (super)
var scope := globals
var routine := 0              # number of the method, event or hook being written
var ending := "TEN"           # what return does
var free_slots := []          # local variables not used yet
var in_event := false         # on_burst: `this` is a bullet
var loops := []               # { out, next, top, styles }, and the switches: { out, styles, is_switch }
var stops := []               # stop_time and mirrored blocks around here: { loops (open then), off (what ends it) }
var inlined := []             # player scripts: the methods being copied
var at_bomb_end := false      # in a bomb's on_end, which can't wait
var returns := ""             # type of the value the method gives back ("" = void)
var result_slots := []        # player scripts: the variables its value goes to
var temps := []               # variables holding values until the end of the statement
var mover := "$SELFX"         # who a move_along moves (an order: another enemy)
var style_now := ""           # the bullet setup this thread has ("" = unknown)

# The parts of this class in their own files
var attack_writer := StgAttacks.new(self)
var player_writer := StgPlayerSide.new(self)
var call_writer := StgCalls.new(self)
var bullet_writer := StgBullets.new(self)
var evaluator := StgExpressions.new(self)

# ---------------------------------------------------------------------------
# Output and errors
# ---------------------------------------------------------------------------

# The result as text
func ecl_text() -> String:
	return "\n".join(out)

# Where each line of it comes from, for the errors found while playing
func source_lines() -> ScriptLines:
	var source := ScriptLines.new()
	source.is_stg = true
	source.files = files.duplicate()
	source.ecl_lines = ecl_lines.duplicate()
	for name in functions:
		source.places.append([functions[name].line, functions[name].get("last_line", 0), in_script(name)])
	for cls in classes:
		if cls.ends_with(PREVIEW):
			continue
		source.places.append([classes[cls].line, classes[cls].get("last_line", 0), in_script(cls)])
		for name in classes[cls].methods:
			var method: Dictionary = classes[cls].methods[name]
			source.places.append([method.line, method.get("last_line", 0), in_script("%s, %s" % [cls, name])])
	return source

# Writes instructions (one or more lines)
func emit(text: String, line: int) -> void:
	for l in text.split("\n"):
		out.append(l if l.ends_with(":") else "\t" + l)
		ecl_lines.append(line)

# Records an error
static var team_path := RegEx.create_from_string("\\bbosses__(\\d+)")   # This.bosses[1]
static var this_path := RegEx.create_from_string("\\bthis(?=\\.\\w|\\s*[-+),;\\]]|$)")   # this.hp, at=this: the compiler's own spelling
func err(line: int, message: String) -> void:
	var text := located(line, message)
	if not errors.has(text):
		errors.append(text)

# Records a warning. name: what silences it
func warn(line: int, name: String, message: String) -> void:
	var text := "%s [%s]" % [located(line, message), name]
	if not warnings.has(text):
		warnings.append(text)

# Warns about what nothing names, but the class being played
func warn_unused(played: String) -> void:
	for name in unused:
		if name != played:
			warn(unused[name], "unused", "%s is never used" % name)

# A text with its names as the script writes them
func in_script(message: String) -> String:
	message = team_path.sub(message, "This.bosses[$1]", true)
	message = StgVisibility.plain_name(this_path.sub(message, "This", true))
	for pack in packs.values():
		message = message.replace(pack.prefix + "__", pack.prefix + ".")
	return message

# A message with its file and line
func located(line: int, message: String) -> String:
	@warning_ignore("integer_division")
	return "%s:%d: %s" % [files[line / LINES_PER_FILE], line % LINES_PER_FILE, in_script(message)]

# The value after an error: fits everywhere, so one mistake gives one message
func bad(line := 0, message := "") -> Dictionary:
	if message != "":
		err(line, message)
	return { "t": "?", "x": "0", "y": "0", "c": true }

# A new label
func new_label(what: String) -> String:
	label_count += 1
	return "__%s%d" % [what, label_count]

# The closest name in a list, as a hint (" - did you mean x?")
static func did_you_mean(name: String, list: Array) -> String:
	var best := ""
	var lowest := maxi(1, name.length() / 3) + 1   # at most a third of it mistyped
	for inner in list:
		var other := StgVisibility.plain_name(inner)
		var d := typo_distance(name.to_lower(), other.to_lower())
		if d < lowest:
			lowest = d
			best = other
	return "" if best == "" else " - did you mean %s?" % best

# How many typos apart two names are (a letter added, missing, wrong, or two
# swapped)
static func typo_distance(a: String, b: String) -> int:
	if absi(a.length() - b.length()) > 4:
		return 99
	var rows := [range(b.length() + 1)]
	for i in range(1, a.length() + 1):
		var row := [i]
		for j in range(1, b.length() + 1):
			var same := a[i - 1] == b[j - 1]
			var d: int = mini(mini(rows[i - 1][j], row[j - 1]) + 1, rows[i - 1][j - 1] + (0 if same else 1))
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				d = mini(d, rows[i - 2][j - 2] + 1)
			row.append(d)
		rows.append(row)
	return rows[-1][-1]

# Shows the errors, or the warnings. True if there are no errors
func finish() -> bool:
	if not quiet:
		for e in errors:
			push_error("STG " + e)
		if errors.is_empty() and shows_warnings:
			for w in warnings:
				push_warning("STG " + w)
	return errors.is_empty()

# ---------------------------------------------------------------------------
# The whole script
# ---------------------------------------------------------------------------

# Compiles a card, boss, enemy or stage to ECL (ecl_text). False if it has errors.
# play: the class to run (a pattern: over and over), "" = the script's main one
func compile(path: String, text: String, play := "") -> bool:
	side = Side.ENEMY
	if read_classes(path, text):
		var first := play if play != "" else main_class(StgLibrary.ENEMY_SIDE + StgLibrary.PATTERNS)
		warn_unused(first)
		if classes.has(first) and is_abstract(first):
			err(classes[first].line, "%s is abstract: it can't be played, only a class that extends it%s" % [first, StgContracts.new(self).examples(first)])
		elif not classes.has(first):
			err(1, "this script has nothing to run: it needs a class that extends SpellCard, Boss, Enemy, Stage, Pattern or Dialogue" if play == "" else "there's no %s" % play)
		else:
			attack_writer.check_fought_alone(first, classes[first].line)
			entry_label(preview_class(first) if call_writer.is_pattern(first) else first, [], true)
		for cls in classes.keys():
			check_class(cls)
		write_queue()
		for cls in classes.keys():   # the patterns nothing runs, for their mistakes
			if call_writer.is_pattern(cls) and not is_abstract(cls) and not is_from_pack(cls) and not units.keys().any(func(u): return u.begins_with(cls + " ")) \
					and not classes.values().any(func(c): return c.parent == cls):
				unit = {}
				in_event = false
				pattern_label(cls, [])
		write_queue()
		if uses_clock:
			# An attack's time ran out: the HP falls to the end of the attack
			emit("__clock:\nPAU 1\nJMP __clock ($TIME > 0)\nEHS $%d\nTEN" % FIRST_LOCAL, 0)
		if more_tagged and errors.is_empty():
			return compile_again(path, text, play)
		check_groups()
		check_messages()
		check_sections()
		write_stage_options(first)
		for number in texts:
			emit("TXT %d | \"%s\"" % [number, texts[number]], 0)
	return finish()

# What the menu and the start of the game read of a stage (OPT)
func write_stage_options(cls: String) -> void:
	if not classes.has(cls) or classes[cls].kind != "Stage":
		return
	for name in StgLibrary.STAGE_OPTIONS:
		var value := setting_value(cls, name)
		var option: Array = StgLibrary.STAGE_OPTIONS[name]
		if not value.c:
			err(get_setting(cls, name).line, "%s is read before the stage starts: true or false" % name)
		elif value.x == option[0]:
			emit("OPT " + option[1], 0)

# Compiles again, now that every class fired into a Group is known: what was
# written before the first shot into it left it out
func compile_again(path: String, text: String, play: String) -> bool:
	var again := StgCompiler.new()
	again.quiet = quiet
	again.tagged = tagged
	var ok := again.compile(path, text, play)
	errors = again.errors
	warnings = again.warnings
	out = again.out
	ecl_lines = again.ecl_lines
	return ok

# Checks how the Groups are used
func check_groups() -> void:
	for name in empty_groups:
		err(empty_groups[name], "nothing is ever fired into %s: Knife.fire(..., group=%s)" % [name, name])
	for tag in tagged:
		var cls: String = tag.get_slice(" ", 0)
		if touched.has(cls):
			err(touched[cls], "%s is fired into a group: bullets can't react to it with touch_class" % cls)

# The number in ECL of the bullets of a class, fired into a Group or not ("")
func group_number(cls: String, group: String, line: int) -> int:
	if group == "":
		return groups.get(cls, 0)
	var tag := cls + " " + group
	if not tag in tagged:
		tagged.append(tag)
		more_tagged = true
	var number := groups.size() + 1 + tagged.find(tag)
	if number >= BulletState.MAX_GROUPS:
		err(line, "too many groups of bullets: %d at most (each class used with .all counts for one, and each class fired into each Group)" % (BulletState.MAX_GROUPS - 1))
	return number

# The groups of a class and of the ones that extend it, one bit each (BTC)
func group_bits(cls: String) -> int:
	if cls == "Bullet":
		return -1
	var bits := 0
	for c in groups:
		if cls in parents(c):
			bits |= 1 << groups[c]
	for k in tagged.size():
		if cls in parents(tagged[k].get_slice(" ", 0)):
			bits |= 1 << (groups.size() + 1 + k)
	return bits

# The bullet of an event a path starts with: { which (0 this, 1 the other), cls,
# member }, {} if none: this.disappear, other.angle
func bullet_before_dot(path: String) -> Dictionary:
	var name := path.get_slice(".", 0)
	if not in_event or unit.has("is_event") or not path.contains("."):
		return {}
	if name == "this":
		return { "which": 0, "cls": unit.cls, "member": path.substr(5) }
	var entry := find_name(name)
	return { "which": 1, "cls": entry.cls, "member": path.substr(name.length() + 1) } if entry.get("k") == "other" else {}

# other.angle, other.power
func other_value(other: Dictionary, line: int) -> Dictionary:
	if StgLibrary.OTHER_VALUES.has(other.member):
		var rule: Array = StgLibrary.OTHER_VALUES[other.member]
		return { "t": rule[0], "x": rule[1], "c": false }
	var fields := [] if other.cls == "Bullet" else class_fields(other.cls)
	var member := visibility.find(other.cls, other.member, "fields", line)
	if member.get("hidden", "") != "":
		return bad(line, member.hidden)
	for k in fields.size():
		if fields[k].name == member.get("name"):
			return { "t": var_type(fields[k].type, line), "x": "other_bullet(%d)" % (StgLibrary.OTHER_VALUES.size() + k), "c": false }
	var known := StgLibrary.OTHER_VALUES.keys() + fields.map(func(f): return f.name)
	return bad(line, "the other bullet has no .%s%s (it has: %s)" % [other.member, did_you_mean(other.member, known), ", ".join(known)])

# this.disappear(), other.set_angle(...)
func write_bullet_order(bullet: Dictionary, node: Dictionary) -> void:
	if not StgLibrary.EVENT_METHODS.has(bullet.member):
		err(node.line, "here a bullet has no %s()%s (it has: %s)" % [bullet.member, did_you_mean(bullet.member, StgLibrary.EVENT_METHODS.keys()), ", ".join(StgLibrary.EVENT_METHODS.keys())])
		return
	var rule: Array = StgLibrary.EVENT_METHODS[bullet.member]
	var values := call_writer.bind(rule[0], node.args, node.line, node.path)
	values["which"] = str(bullet.which)
	emit(rule[1].format(values), node.line)

# Writes the code that's left, which can ask for more
func write_queue() -> void:
	while not queue.is_empty() or not hooks.is_empty():
		if not queue.is_empty():
			queue.pop_front().call()
		else:
			write_hook(hooks.pop_front())

# An attack that runs a pattern over and over, to look at it
const PREVIEW := "__preview"
func preview_class(pattern: String) -> String:
	var name := pattern + PREVIEW
	var node: Dictionary = StgParser.new().parse("class %s : NonSpell { hp = 100000; time = 600s; void main() { forever { run(%s()); wait(60f); } } }" % [name, pattern])[0]
	node.line = classes[pattern].line
	node.kind = "NonSpell"
	for setting in node.settings.values():
		setting.line = node.line
	classes[name] = node
	return name

# Compiles a shot type and its bomb to PlayerScript text:
# { name, shot, bomb ("" if none), duration, invincibility }, {} if it has errors
func compile_player(path: String, text: String, p_sprites := []) -> Dictionary:
	sprites = p_sprites
	side = Side.SHOT
	var result := {}
	if read_classes(path, text):
		var shot := main_class(["ShotType"])
		warn_unused(shot)
		if shot == "":
			err(1, "a character's shot needs a class that extends ShotType")
		else:
			result = { "name": text_setting(shot, "name", shot), "shot": "", "bomb": "", "duration": 0, "invincibility": 0, "player_speed": 256 }
			player_writer.write_player_script(shot)
			result.shot = ecl_text()
			result.shot_lines = source_lines()
			var given := get_setting(shot, "bomb")
			var bomb: String = given.value.get("path", "") if not given.is_empty() else ""
			if not given.is_empty() and (not classes.has(bomb) or classes[bomb].kind != "Bomb"):
				err(given.line, "bomb needs a class that extends Bomb")
			elif bomb != "":
				side = Side.BOMB
				out.clear()
				ecl_lines.clear()
				player_writer.write_player_script(bomb)
				result.bomb = ecl_text()
				result.bomb_lines = source_lines()
				for name in ["duration", "invincibility", "player_speed"]:
					var v := setting_value(bomb, name)
					if not v.x.is_valid_int():
						err(classes[bomb].line, "%s can't depend on anything" % name)
					result[name] = v.x.to_int()
	return result if finish() else {}

# Reads the script, the files it uses, and their classes and constants
func read_classes(path: String, text: String) -> bool:
	var tree := []
	var tokens := []
	read_file(path, text, tree, tokens)
	if not errors.is_empty():
		return false
	var structs := StgStructs.new()
	for node in tree:
		if node.n == "struct" and is_taken(node.name):
			err(node.line, "%s is a built-in name: pick another one" % node.name)
	if errors.is_empty():   # before StgThis and StgStructs change what the script says
		StgWarnings.new().check(tree, self, home_pack(path))
	var contracts := StgContracts.new(self)   # (not kept: it holds this compiler)
	contracts.read(tree)
	contracts.add_interface_methods(tree)
	StgThis.new().check(tree, classes, err, pack_at)
	structs.expand(tree, err)
	for node in tree:
		if node.n == "class":
			add_class(node)
		elif node.n == "var" and node.type == "Bullet":
			add_one_line_bullet(node)
		elif node.n == "function":
			if functions.has(node.name):
				err(node.line, "there are two methods called %s" % node.name)
			functions[node.name] = node
	for node in tree:
		if node.n == "enum":
			add_enum(node)
	for cls in classes:
		classes[cls].kind = find_kind(cls)
	if not errors.is_empty():
		return false
	for name in structs.structs:
		if classes.has(name) or enums.has(name):
			err(1, "%s is a struct and something else: pick another name" % name)
	scan_tokens(tokens)
	for inner in structs.lists:   # waves.add(...) changes the lists it's made of
		var name := StgVisibility.plain_name(inner)
		if changed_lists.has(name):
			for field in structs.lists[inner]:
				changed_lists["%s.%s" % [name, field]] = true
	for node in tree:
		if node.n == "const" or (node.n == "var" and node.type != "Bullet"):
			scope = globals
			declare_constant(node)
	for cls in classes:
		check_members(cls)
	contracts.check(tree)
	for name in functions:
		if name == "main" or name.begins_with("on_"):
			err(functions[name].line, "%s goes in a class" % name)
		elif classes.has(name):
			err(functions[name].line, "%s is a class: pick another name" % name)
		elif enums.has(name):
			err(functions[name].line, "%s is an enum: pick another name" % name)
		check_method(functions[name])
	return errors.is_empty()

# Parses a file, after the ones it uses (each once). pack: the one it's in
func read_file(path: String, text: String, tree: Array, tokens: Array, pack := "") -> void:
	var number := files.size()
	files.append(path)
	if not quiet and not path.contains("#"):   # (a pack's class is a text of ours)
		ECLScripts.note_file(path, text)
	var parser := StgParser.new()
	parser.first_line = number * LINES_PER_FILE + 1
	parser.tokenize(text)
	if parser.error == "":
		var prefixes := []   # of the packs this file uses
		for i in parser.tokens.size() - 2:
			if parser.tokens[i].t == "use" and parser.tokens[i + 1].t == "pack" and parser.tokens[i + 2].k == "str":
				prefixes.append(read_pack(parser.tokens[i + 2].t, parser.tokens[i].line, tree, tokens))
		check_pack_names(parser.tokens, prefixes)
		parser.tokens = rename_tokens(parser.tokens, prefixes, packs.get(pack, {}))
	silenced.merge(parser.silenced)
	silenced_in_file[number] = parser.silenced_in_file
	var nodes := parser.parse_tokens()
	if parser.error != "":
		err(parser.error_line, parser.error)
		return
	for node in nodes:
		if node.n == "use" and not node.pack:
			var other := ECLParser.resolve_path(path, node.file)
			if files.has(other):
				continue
			if pack != "" and other.get_base_dir() != path.get_base_dir():
				err(node.line, "a pack only uses its own files, and other packs")
				continue
			if not FileAccess.file_exists(other):
				err(node.line, "there's no file '%s'" % node.file)
				continue
			read_file(other, FileAccess.get_file_as_string(other), tree, tokens, pack)
	tree.append_array(nodes)
	tokens.append_array(parser.tokens)

# The pack a line is in: the folder its file is in, "" for none
func pack_at(line: int) -> String:
	@warning_ignore("integer_division")
	var folder := files[line / LINES_PER_FILE].get_base_dir()
	return folder.get_file() if folder.get_base_dir() == ScriptFolder.packs() else ""

# The pack a script plays: vault for .../packs/vault#Opening, "" for a script
static func home_pack(path: String) -> String:
	return path.get_slice("#", 0).get_file() if path.contains("#") else ""

# Checks that Petals.Something isn't a pack_private name of another pack
func check_pack_names(tokens: Array, prefixes: Array) -> void:
	for i in tokens.size() - 2:
		if not tokens[i].t in prefixes or tokens[i].k != "name" or tokens[i + 1].t != "." or (i > 0 and tokens[i - 1].t == "."):
			continue
		var pack: String = packs.keys().filter(func(p): return packs[p].prefix == tokens[i].t)[0]
		if packs[pack].names.get(tokens[i + 2].t, false) and pack_at(tokens[i].line) != pack:
			err(tokens[i].line, "%s is pack_private in %s: only the scripts of its pack can use it" % [tokens[i + 2].t, tokens[i].t])

# Reads a pack's files (once), and gives back what goes before its names ("" if
# it can't be read). Its folder: scripts, and pack.json (its name, author...)
func read_pack(pack: String, line: int, tree: Array, tokens: Array) -> String:
	if packs.has(pack):
		return packs[pack].prefix
	var info := pack_info(pack)
	if info.has("error"):
		err(line, info.error)
		return ""
	if packs.values().any(func(p): return p.prefix == info.name):
		err(line, "two packs are called %s" % info.name)
		return ""
	packs[pack] = { "prefix": info.name, "names": {} }
	var dir := ScriptFolder.packs() + "/" + pack
	if not quiet:
		ECLScripts.note_file(dir + "/pack.json", FileAccess.get_file_as_string(dir + "/pack.json"))
	var texts := {}
	for file in pack_files(pack):
		texts[file] = FileAccess.get_file_as_string(dir + "/" + file)
		var parser := StgParser.new()
		parser.tokenize(texts[file])
		packs[pack].names.merge(declared_names(parser.tokens))
	for file in texts:
		if not files.has(dir + "/" + file):
			read_file(dir + "/" + file, texts[file], tree, tokens, pack)
	return info.name

# What a pack's pack.json says: { name, author... }, or { error }
static func pack_info(pack: String) -> Dictionary:
	var path := "%s/%s/pack.json" % [ScriptFolder.packs(), pack]
	if not pack.is_valid_filename() or not FileAccess.file_exists(path):
		return { "error": "there's no pack '%s' (a folder of %s with a pack.json)" % [pack, ScriptFolder.packs()] }
	var info = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not info is Dictionary or not str(info.get("name", "")).is_valid_ascii_identifier() or "__" in info.name:
		return { "error": "the pack.json of '%s' needs a name that can be written in a script: { \"name\": \"Petals\" }" % pack }
	if StgLibrary.CLASSES.has(info.name) or StgLibrary.NAMES.has(info.name) or info.name in ["Field", "Background", "Screen", "Panel"]:
		return { "error": "the pack '%s' can't be called %s: it's a built-in name" % [pack, info.name] }
	return info

# Every pack, sorted
static func list_packs() -> Array:
	var list := Array(DirAccess.get_directories_at(ScriptFolder.packs())).filter(func(d): return FileAccess.file_exists("%s/%s/pack.json" % [ScriptFolder.packs(), d]))
	list.sort()
	return list

# The scripts of a pack, sorted
static func pack_files(pack: String) -> Array:
	var list := Array(DirAccess.get_files_at(ScriptFolder.packs() + "/" + pack)).filter(func(f): return f.get_extension() == "ir5f")
	list.sort()
	return list

# The patterns of a pack, by name
static func pack_patterns(pack: String) -> Array:
	return pack_classes(pack, StgLibrary.PATTERNS)

# The classes of a pack of some kinds, by name: its patterns, cards, stages...
# (not the pack_private ones: they're parts of the others)
static func pack_classes(pack: String, kinds: Array) -> Array:
	var reader := StgCompiler.new()
	if not reader.read_classes(pack, "use pack \"%s\";" % pack):
		reader.finish()
		return []
	var start: String = reader.packs[pack].prefix + "__"
	return reader.classes.keys().filter(func(c): return c.begins_with(start) and reader.classes[c].kind in kinds and not reader.is_abstract(c) and not reader.attack_writer.needs_team(c) \
			and StgVisibility.word_of(reader.classes[c]) != "pack_private").map(func(c): return c.trim_prefix(start))

# The names a file declares outside its classes -> true if they're pack_private
static func declared_names(tokens: Array) -> Dictionary:
	var names := {}
	var depth := 0
	var is_hidden := false   # pack_private is before the declaration being read
	for i in tokens.size() - 1:
		var t: Dictionary = tokens[i]
		if t.k == "op" and t.t in ["{", "("]:
			depth += 1
		elif t.k == "op" and t.t in ["}", ")"]:
			depth -= 1
		elif depth == 0 and t.k == "name" and t.t == "pack_private":
			is_hidden = true
		elif depth == 0 and t.k == "name" and i > 0 and tokens[i - 1].t in ["enum", "struct", "interface"]:
			names[t.t] = is_hidden
			is_hidden = false
		elif depth == 0 and t.k == "name" and i > 0 and tokens[i + 1].t in [":", "=", "("] + ([";"] if tokens[i - 1].t == "Group" else []) and (tokens[i - 1].k == "name" or tokens[i - 1].t == "]"):
			names[t.t] = is_hidden
			is_hidden = false
	return names

# Gives the names of packs the ones they have here: Petals.Flower becomes
# Petals__Flower, and in the pack's own files Flower does
static func rename_tokens(tokens: Array, prefixes: Array, own: Dictionary) -> Array:
	var list := []
	var i := 0
	while i < tokens.size():
		var t: Dictionary = tokens[i]
		if t.k == "name" and not (i > 0 and tokens[i - 1].t == "."):
			# Petals.Sound.BELL, and Sound.BELL in the pack itself: its own assets
			var at: int = i + 2 if t.t in prefixes and i + 4 < tokens.size() and tokens[i + 1].t == "." else i
			if AssetList.PREFIXES.has(tokens[at].t) and at + 2 < tokens.size() and tokens[at + 1].t == ".":
				var asset: String = AssetList.pack_prefix(t.t if at != i else own.get("prefix", "")) + tokens[at + 2].t
				if at != i or AssetList.table(AssetList.PREFIXES[t.t]).has(asset):
					list.append_array([tokens[at], tokens[at + 1], tokens[at + 2].merged({ "t": asset }, true)])
					i = at + 3
					continue
			if t.t in prefixes and i + 2 < tokens.size() and tokens[i + 1].t == "." and tokens[i + 2].k == "name":
				list.append(t.merged({ "t": t.t + "__" + tokens[i + 2].t }, true))
				i += 3
				continue
			# Not speed = 2px (a setting, or an argument's name), unless it's the declaration
			var is_given: bool = i > 0 and tokens[i + 1].t == "=" and tokens[i - 1].k != "name" and tokens[i - 1].t != "]"
			if own.get("names", {}).has(t.t) and not is_given:
				t = t.merged({ "t": own.prefix + "__" + t.t }, true)
		list.append(t)
		i += 1
	return list

# Test for a class that comes from a pack
func is_from_pack(cls: String) -> bool:
	return packs.values().any(func(p): return cls.begins_with(p.prefix + "__"))

# The class a file is about: its last one of the first of these kinds it has
# (a stage, or else a boss, or else a card, or else an enemy)
func main_class(kinds: Array) -> String:
	var best := ""
	var best_rank := 99
	for cls in classes:
		if classes[cls].line >= LINES_PER_FILE or not classes[cls].kind in kinds or is_abstract(cls) or attack_writer.needs_team(cls):
			continue
		var rank: int = { "Stage": 0, "Boss": 1, "BossTeam": 1, "Enemy": 3, "Pattern": 4, "Dialogue": 5, "Entity": 6, "Item": 6 }.get(classes[cls].kind, 2)
		if rank <= best_rank:
			best_rank = rank
			best = cls
	return best

# Notes every name= of the script, and the Bullet classes used as a group
# (Knife.all, touch_class = Knife), which get a number with their children
func scan_tokens(tokens: Array) -> void:
	var wanted := {}
	for i in tokens.size() - 2:
		if tokens[i].k != "name":
			continue
		if tokens[i].t in KEPT_AREAS:
			uses_areas = true
		if tokens[i].t == "place_wall":
			uses_walls = true
		if tokens[i].t == "set_game_speed":
			uses_slow_motion = true
		if tokens[i + 1].t == "." and tokens[i + 2].t == "start" or tokens[i].t == "bosses" and tokens[i + 1].t == "[":
			tests_kinds = true
		if tokens[i].t == "is":
			tests_kinds = true
		if tokens[i].t == StgLibrary.MOVE_HOOK or (tokens[i].t == "Player" and tokens[i + 1].t == "." and tokens[i + 2].t in StgLibrary.PLAYER_EFFECTS + StgLibrary.PLAYER_ORDERS):
			uses_player_effects = true
		if tokens[i].t == "hp" and tokens[i + 1].t == "=" and i > 0 and tokens[i - 1].t in ["(", ","]:
			bullets_have_hp = true
		if tokens[i].t in ["find_nearest", "find_all", "count_enemies"] and tokens[i + 1].t == "(" and (classes.has(tokens[i + 2].t) or interfaces.has(tokens[i + 2].t)) \
				and not searched.has(tokens[i + 2].t):
			searched[tokens[i + 2].t] = 1 << searched.size()
		if tokens[i + 1].t == "[" or (tokens[i + 1].t == "." and StgLibrary.LIST_METHODS.has(tokens[i + 2].t)):
			evaluator.note_changed_list(tokens, i)
		if tokens[i + 1].t == "=":
			setting_names[tokens[i].t] = true
			if tokens[i].t == "touch_class":
				wanted[tokens[i + 2].t] = true
		elif tokens[i].t == "on_touch" and tokens[i + 1].t == "(":
			wanted[tokens[i + 2].t] = true
		elif tokens[i + 1].t == "." and tokens[i + 2].t == "all":
			wanted[tokens[i].t] = true
	for cls in classes:
		if classes[cls].kind == "Bullet" and parents(cls).any(func(c): return wanted.has(c)):
			groups[cls] = groups.size() + 1
			if groups.size() >= BulletState.MAX_GROUPS:
				err(classes[cls].line, "too many Bullet classes used with .all (%d at most, with the classes that extend them)" % (BulletState.MAX_GROUPS - 1))

# ---------------------------------------------------------------------------
# Classes
# ---------------------------------------------------------------------------

# Test for a name the language already has
static func is_taken(name: String) -> bool:
	return StgLibrary.CLASSES.has(name) or StgLibrary.NAMES.has(name) or name in OBJECT_TYPES or name == StgLibrary.TEAM_CARD \
			or name in StgLibrary.VALUE_TYPES + ["Point", "Player", "Field", "Background", "Screen", "Panel", "Camera", "Rules", "Sprite", "Option", "Text", "Object"] + StgLibrary.HANDLES

# enum Phase { CALM, ANGRY }: a type, whose values are 0, 1, 2...
func add_enum(node: Dictionary) -> void:
	if enums.has(node.name):
		err(node.line, "there are two enums called %s" % node.name)
	elif classes.has(node.name):
		err(node.line, "%s is a class: pick another name" % node.name)
	elif is_taken(node.name):
		err(node.line, "%s is a built-in name: pick another one" % node.name)
	enums[node.name] = node

# Records a class
func add_class(node: Dictionary) -> void:
	if classes.has(node.name):
		err(node.line, "there are two classes called %s" % node.name)
		return
	if is_taken(node.name):
		err(node.line, "%s is a built-in name: pick another one" % node.name)
	node.kind = ""
	classes[node.name] = node

# Bullet rice = Bullet(Shape.RICE, Color.RED): a class with only settings
func add_one_line_bullet(node: Dictionary) -> void:
	var value: Dictionary = node.value
	var parent: String = value.get("path", "")
	if value.get("n") != "call" or (parent != "Bullet" and not classes.has(parent)):
		err(node.line, "write Bullet %s = Bullet(Shape.RICE, Color.RED);" % node.name)
		return
	var settings := {}
	var given := call_writer.bind_nodes(StgLibrary.BULLET_SETTINGS, value.args, node.line, parent)
	for name in given:
		settings[name] = { "value": given[name], "line": node.line }
	add_class({ "n": "class", "name": node.name, "parent": parent, "settings": settings, "fields": [], "methods": {}, "line": node.line, "visibility": node.visibility })

# The built-in class a class comes from
func find_kind(cls: String) -> String:
	var seen := []
	var at := cls
	while classes.has(at):
		if at in seen:
			err(classes[cls].line, "%s extends itself" % cls)
			return "Enemy"
		seen.append(at)
		var parent: String = classes[at].parent
		if parent == StgLibrary.TEAM_CARD:
			err(classes[at].line, "say which type of attack it is too: class %s : SpellCard, TeamCard (or NonSpell, TimeoutCard, LastWord, FinalCard)" % at)
			return "SpellCard"
		if interfaces.has(parent) and not StgLibrary.CLASSES.has(parent):
			err(classes[at].line, "%s is an interface: the class it extends goes first, like class %s : Entity, %s" % [parent, at, parent])
			return "Entity"
		if StgLibrary.CLOSED_CLASSES.has(parent):
			err(classes[at].line, "no class can extend %s: %s" % [parent, StgLibrary.CLOSED_CLASSES[parent].format({ "class": at })])
			return "Entity"
		if not classes.has(parent) and not StgLibrary.CLASSES.has(parent):
			err(classes[at].line, "unknown class %s%s" % [parent, did_you_mean(parent, classes.keys() + StgLibrary.CLASSES.keys())])
			return "Enemy"
		at = parent
	return at

# A class and the ones it extends, itself first
func parents(cls: String) -> Array:
	var list := []
	while classes.has(cls) and not cls in list:
		list.append(cls)
		cls = classes[cls].parent
	return list

# The same, with all their interfaces
func kinds_of(cls: String) -> Array:
	return StgContracts.kinds_of(cls, classes, interfaces)

# Test for a class that only others can extend: nothing is one itself
func is_abstract(cls: String) -> bool:
	return classes[cls].get("is_abstract", false)

# A setting of a class, its own or inherited: { value, line, cls }, {} if not set
func get_setting(cls: String, name: String) -> Dictionary:
	for c in parents(cls):
		if classes[c].settings.has(name):
			var found: Dictionary = classes[c].settings[name].duplicate()
			found.cls = c
			return found
	return {}

# The value of a setting, or its default
func setting_value(cls: String, name: String) -> Dictionary:
	for p in StgLibrary.signature(StgLibrary.CLASSES[classes[cls].kind]):
		if p.name != name:
			continue
		var given := get_setting(cls, name)
		if given.is_empty():
			return { "t": p.type, "x": p.default.get_slice(" ", 0), "y": p.default.get_slice(" ", 1), "c": true }
		var here := scope
		scope = class_scope(given.cls)
		var v := evaluator.eval(given.value)
		scope = here
		need(p.type, v, given.line, name)
		return v
	return bad()

# A setting that's a text
func text_setting(cls: String, name: String, default := "") -> String:
	var v := setting_value(cls, name)
	return v.x if v.x != "" else default

# A method of a class, its own or inherited, or one outside the classes:
# [the class it's in ("": none), the method], [] if there's none
func find_method(cls: String, name: String) -> Array:
	if interfaces.has(cls):
		for asked in StgContracts.asked_methods(kinds_of(cls), interfaces):
			if asked.method.name == name:
				return [asked.from, asked.method]
		return []
	for c in parents(cls):
		if classes[c].methods.has(name):
			return [c, classes[c].methods[name]]
	return ["", functions[name]] if functions.has(name) else []

# A method from its class ("": outside the classes)
func method_of(cls: String, name: String) -> Dictionary:
	return functions[name] if cls == "" else classes[cls].methods[name]

# Every method of a class, inherited ones too
func method_names(cls: String) -> Array:
	if interfaces.has(cls):
		return StgContracts.asked_methods(kinds_of(cls), interfaces).map(func(a): return a.method.name)
	var names := []
	for c in parents(cls):
		for m in classes[c].methods:
			if not m in names:
				names.append(m)
	return names

# The constants of a class, and of the ones it extends
func class_scope(cls: String) -> Dictionary:
	if not scopes.has(cls):
		var s := { "names": {}, "up": globals }
		scopes[cls] = s
		var here := scope
		scope = s
		var chain := parents(cls)
		chain.reverse()
		for c in chain:
			for f in classes[c].fields:
				if is_constant(f) and not evaluator.is_changing_list(f):
					declare_constant(f)
					if f.n != "const" and s.names.has(f.name):   # This.path, This.group: fields too
						s.names["this." + f.name] = s.names[f.name]
		scope = here
	return scopes[cls]

# Test for a const, a list or a curve among a class's fields
static func is_constant(f: Dictionary) -> bool:
	return f.n == "const" or f.type in OBJECT_TYPES or f.list

# The fields of a class that change, inherited ones first
func class_fields(cls: String) -> Array:
	var list := []
	var chain := parents(cls)
	chain.reverse()
	for c in chain:
		list.append_array(classes[c].fields.filter(func(f): return not is_constant(f)))
	return list

# The lists that can change among a class's fields
func class_lists(cls: String) -> Array:
	var list := []
	var chain := parents(cls)
	chain.reverse()
	for c in chain:
		list.append_array(classes[c].fields.filter(evaluator.is_changing_list))
	return list

# Checks a class's settings, fields and methods
func check_members(cls: String) -> void:
	var c: Dictionary = classes[cls]
	var known := StgLibrary.signature(StgLibrary.CLASSES[c.kind]).map(func(p): return p.name)
	if c.kind == "Boss":
		known.append("bars")
	if c.kind == "BossTeam":
		known.append("bosses")
	if c.kind == "ShotType":
		known.append("bomb")
	var field_list := class_fields(cls)
	var fields := field_list.map(func(f): return f.name)
	if c.kind == "Map":
		known.append("rows")
	for name in c.settings:
		var field := visibility.find(cls, name.get_slice(".", 0), "fields", c.settings[name].line)
		if not name in known and field.get("hidden", "") != "":
			err(c.settings[name].line, field.hidden)
			continue
		if name in known or name in fields or (c.kind == "Map" and name.length() == 1):
			continue
		if name == "hp" and c.kind == "Boss":
			err(c.settings[name].line, "a boss's HP are its attacks': hp = ...; goes in them")
		elif name == "time" and c.kind == "LastWord":
			err(c.settings[name].line, "a Last Word has no time: the boss has to be shot down")
		elif name == "time" and c.kind == "FinalCard":
			err(c.settings[name].line, "a final card has no time: only its HP ends it")
		elif name == "hp" and c.kind == "TimeoutCard":
			err(c.settings[name].line, "a timeout card has no HP: the boss can't be shot")
		else:
			err(c.settings[name].line, "%s has no setting %s%s (a new field needs its type: int %s = ...;)" % [c.kind, name, did_you_mean(name, known + fields), name])
	for i in fields.size():
		if fields.find(fields[i]) != i:
			err(field_list[i].line, "%s has two fields called %s" % [cls, fields[i]])
		elif StgVisibility.plain_name(fields[i]) in known:
			err(field_list[i].line, "%s is a setting of every %s: give it a value without a type" % [fields[i], c.kind])
	if not get_setting(cls, "bounces").is_empty() and not get_setting(cls, "wraps").is_empty():
		err(c.line, "%s has bounces and wraps: it can only do one of them at the sides of the field" % cls)
	if c.kind == "Bullet":
		if fields.size() > BulletState.VALUE_COUNT:
			err(field_list[BulletState.VALUE_COUNT].line, "a bullet carries %d values at most" % BulletState.VALUE_COUNT)
		for f in field_list:
			if StgVisibility.plain_name(f.name) in bullet_names():
				err(f.line, "%s is already something of every bullet, or of its shots: pick another name" % f.name)
	elif not fields.is_empty() and c.kind in ["PlayerShot", "ShotType"]:
		err(field_list[0].line, "a %s can't have fields that change: use const, or variables in main" % c.kind)
	var changing := class_lists(cls)
	if not changing.is_empty() and c.kind in ["Bullet", "Curve", "PlayerShot", "ShotType", "Bomb"]:
		err(changing[0].line, "a %s can't have a list that changes" % c.kind)
	if c.kind == "Map" and not field_list.is_empty():
		err(field_list[0].line, "a Map has no fields: rows = [...]; and what its letters are, like F = Fairy;")
	var engine: Array = StgLibrary.ENGINE_METHODS[c.kind]
	for name in c.methods:
		var m: Dictionary = c.methods[name]
		if name == "get_point" and c.kind == "Curve":
			if m.type != "Point" or m.params.size() != 1 or m.params[0].type != "Angle":
				err(m.line, "a curve's get_point is written Point get_point(Angle t) { }")
			continue
		if name in engine:
			if name == "on_touch" and c.kind == "Bullet":
				if m.params.size() != 1 or (m.params[0].type != "Bullet" and (not classes.has(m.params[0].type) or classes[m.params[0].type].kind != "Bullet")):
					err(m.line, "a bullet's on_touch says which bullets: void on_touch(Star other) { } (or Bullet other, for all of them)")
			elif StgLibrary.ENGINE_PARAMS.has(name):
				var rule: Array = StgLibrary.ENGINE_PARAMS[name]
				if m.params.size() != 1 or m.params[0].type != rule[0]:
					err(m.line, "%s is written %s { }" % [name, rule[1]])
			elif not m.params.is_empty():
				err(m.line, "%s is called by the engine, with no parameters: give the class fields instead" % name)
			if m.type != "void":
				err(m.line, "%s is called by the engine, which needs no value: write void %s()" % [name, name])
			continue
		if c.kind in ["Bullet", "PlayerShot"] or name.begins_with("on_") or name == "main":
			err(m.line, "%s %s has no method %s%s%s" % ["an" if c.kind[0] in "AEIOU" else "a", c.kind, name, did_you_mean(name, engine), "" if engine.is_empty() else " (it has %s)" % ", ".join(engine)])
		check_method(m)

# The names a Bullet's fields can't have: this.angle..., fire_ring(amount=)...
static func bullet_names() -> Array:
	var names := ["at"] + StgLibrary.BULLET_VALUES.keys().map(func(v): return v.trim_prefix("this."))
	for shot in StgLibrary.SHOTS.values():
		names.append_array(StgLibrary.signature(shot[0]).map(func(p): return p.name))
	return names

# Checks a method's name and types
func check_method(m: Dictionary) -> void:
	if is_engine_word(StgVisibility.plain_name(m.name)):
		err(m.line, "%s() is already a built-in function: pick another name" % m.name)
	if m.params.size() > MAX_PARAMS:
		err(m.line, "%s has %d parameters: a method takes %d at most" % [m.name, m.params.size(), MAX_PARAMS])
	for p in m.params:
		p.type = var_type(p.type, m.line)
	if not m.type in ["void", "Point"]:
		m.type = var_type(m.type, m.line)

# Test for a built-in function
static func is_engine_word(name: String) -> bool:
	return StgLibrary.FUNCTIONS.has(name) or StgLibrary.BOMB_FUNCTIONS.has(name) or StgLibrary.MATH.has(name) \
			or name in SPECIAL or name in SPECIAL_MATH or StgLibrary.HOOKS.has(name) or name in StgLibrary.TALK or name == "circle"

# Compiles a class even if nothing uses it, so its mistakes show (not one that
# others extend, or that's abstract: it may leave things for them to set)
func check_class(cls: String) -> void:
	var kind: String = classes[cls].kind
	if is_from_pack(cls) or is_abstract(cls) or classes.values().any(func(c): return c.parent == cls):
		return
	if kind == "Bullet":
		bullet_writer.bullet_ecl(cls, {}, classes[cls].line)
	elif kind == "Curve":
		curve_label(cls, [])
	elif kind in StgLibrary.ATTACKS:   # written with its boss, if it has one
		for other in classes.keys():
			var bars: Dictionary = classes[other].settings.get("bars", {})
			if str(bars.get("value", "")).contains("\"%s\"" % cls):
				return
		if attack_writer.is_team_card(cls):
			err(classes[cls].line, "%s is in no boss's bars: a TeamCard is listed by every boss of a team" % cls)
			return
		entry_label(cls, [])
	elif kind in StgLibrary.ENEMY_SIDE:
		if not entries.keys().any(func(key): return key.begins_with(cls + " ")):
			entry_label(cls, [])
		for name in method_names(cls):
			method_label(unit_of(cls), find_method(cls, name)[0], name)

# A constant or curve
func declare_constant(node: Dictionary) -> void:
	if node.list:
		declare_list(node)
		return
	if node.n == "var" and not node.type in OBJECT_TYPES:
		err(node.line, "outside a class, only constants: const %s %s (a variable is a field of its class)" % [node.type, node.name])
		return
	if scope.names.has(node.name):
		err(node.line, "%s is already declared" % node.name)
	check_name(node.name, node.line)
	var v := evaluator.eval(node.value)
	if node.type in OBJECT_TYPES:
		need(node.type, v, node.line, node.name)
		if v.t == "Bezier":
			bullet_writer.curve_ecl(v, false, node.line)
	else:
		var type: String = "Point" if node.type == "Point" else var_type(node.type, node.line)
		if type == "Text":
			v = evaluator.as_text_number(v)
		need(type, v, node.line, node.name)
		if not v.c:
			err(node.line, "const %s can't depend on things that change during the game" % node.name)
		if v.t != "?":
			v = v.duplicate()
			v.t = type
			v.erase("zero")
	scope.names[node.name] = { "k": "value", "v": v }

# Color[] rainbow = [Color.RED, Color.ORANGE]: its values never change
func declare_list(node: Dictionary) -> void:
	if scope.names.has(node.name):
		err(node.line, "%s is already declared" % node.name)
	check_name(node.name, node.line)
	var type: String = "Point" if node.type == "Point" else var_type(node.type, node.line)
	var items := []
	if node.value.get("n") != "list" or node.value.items.is_empty():
		err(node.line, "a list needs its values: %s[] %s = [%s, ...];" % [node.type, node.name, "..." if type == "?" else wanted_text(type).get_slice("like ", 1)])
	elif is_enemy(type):
		err(node.line, "a list holds values that never change: enemies can't go in it")
	elif type in StgLibrary.HANDLES:
		err(node.line, "a list holds values that never change: a %s can't go in it%s" % [type, " (for several lasers, fire them into a Group)" if type == "Laser" else ""])
	elif node.value.items.size() > MAX_LIST:
		err(node.line, "a list holds %d values at most" % MAX_LIST)
	else:
		for item in node.value.items:
			var v := evaluator.eval_as(type, item)
			need(type, v, node.line, node.name)
			if not v.c:
				err(node.line, "the values of a list can't depend on things that change during the game")
			items.append(v)
	if items.is_empty():
		items = [bad()]
	scope.names[node.name] = { "k": "list", "type": type, "items": items }

# Checks that a new name doesn't hide something built in
func check_name(name: String, line: int) -> void:
	name = StgVisibility.plain_name(name)
	if classes.has(name):
		err(line, "%s is a class: pick another name" % name)
	elif enums.has(name):
		err(line, "%s is an enum: pick another name" % name)
	elif interfaces.has(name):
		err(line, "%s is an interface: pick another name" % name)
	elif StgLibrary.VALUES.has(name) or StgLibrary.NAMES.has(name) or StgLibrary.CLASSES.has(name) \
			or name in OBJECT_TYPES or name in ["Background", "Screen", "Panel", "Field", "Sprite"]:
		err(line, "%s is a built-in name: pick another one" % name)

# Checks a variable's type
func var_type(type: String, line: int) -> String:
	if type == "bool":
		return "int"
	if type in StgLibrary.VALUE_TYPES or type == "?" or enums.has(type):
		return type
	if side == Side.ENEMY:
		if type in StgLibrary.ENEMY_KINDS or is_enemy(type):
			return { "Boss": "Enemy", "Item": "Entity" }.get(type, type)
		if classes.has(type) and classes[type].kind in StgLibrary.ENEMY_KINDS:
			return enemy_type(type)
		if interfaces.has(type):
			return enemy_type(type)
		if type in StgLibrary.HANDLES + ["Text"]:
			return type
	if StgLibrary.NAMES.has(type) and StgLibrary.NAMES[type].size() == 2:
		return type
	if type.capitalize() in StgLibrary.VALUE_TYPES + ["Point", "Text"] and type != "Point":
		err(line, "the type is written %s, not %s" % [type.capitalize(), type])
	elif type == "Point":
		err(line, "a point is kept in a variable of a method, or a const: here, keep its x and its y in two lengths")
	elif classes.has(type) and classes[type].kind == "Curve":
		err(line, "a curve's type is Curve: Curve path = %s();" % type)
	elif type == "Group":
		err(line, "a group isn't a variable: declare it on its own, Group left;")
	elif type in OBJECT_TYPES or classes.has(type) or StgLibrary.CLASSES.has(type):
		err(line, "a %s can't be kept in a variable" % type)
	else:
		err(line, "unknown type %s%s (types: int, Length, Angle, Frames, Scale, or a prefix like Color)" % [type, did_you_mean(type, StgLibrary.VALUE_TYPES + enums.keys())])
	return "?"

# Test for the type of an enemy kept in a variable
static func is_enemy(type: String) -> bool:
	return type.get_slice(":", 0) in ["Enemy", "Entity"]

# The type of a variable that holds one of a class
func enemy_type(cls: String) -> String:
	return ("Entity:" if not classes.has(cls) or classes[cls].kind in ["Entity", "Item"] else "Enemy:") + cls   # an interface: anything

# ---------------------------------------------------------------------------
# Units: a class as the engine runs it
# ---------------------------------------------------------------------------

# Makes a class's unit: its fields get their variables, after its boss's.
# kept: how many of a method's variables are fields (a pattern's)
func make_unit(cls: String, prefix: String, first_slot := 0) -> Dictionary:
	var u := { "cls": cls, "prefix": prefix, "slots": first_slot, "fields": [], "lists": [], "done": {}, "kept": 0,
			"function_scope": { "names": {}, "up": globals },
			"scope": { "names": class_scope(cls).names.duplicate(), "up": globals } }
	for f in class_fields(cls):
		check_name(f.name, f.line)
		if u.slots - (FIRST_LOCAL if first_slot >= FIRST_LOCAL else 0) >= EnemyState.SHARED_VARS:
			err(f.line, "too many fields: %d at most, a boss's and its attack's together" % EnemyState.SHARED_VARS)
			break
		var entry := { "k": "var", "type": var_type(f.type, f.line), "slot": u.slots, "routine": -1 }
		u.scope.names[f.name] = entry
		u.scope.names["this." + f.name] = entry
		u.fields.append({ "name": f.name, "type": entry.type, "slot": u.slots, "value": f.value, "line": f.line })
		u.slots += 1
	for f in class_lists(cls):
		var entry := evaluator.make_array(f, first_slot < FIRST_LOCAL, true)
		u.scope.names[f.name] = entry
		u.scope.names["this." + f.name] = entry
		u.lists.append([entry, f])
	return u

# The unit of an enemy, boss or stage (one per class)
func unit_of(cls: String) -> Dictionary:
	if not units.has(cls):
		units[cls] = make_unit(cls, cls)
	return units[cls]

# The unit of a bullet's events: its fields are in $37-$40, from what it carries
func bullet_unit(cls: String) -> Dictionary:
	if not units.has(cls):
		var first := FIRST_LOCAL + EnemyState.EVENT_VARS
		units[cls] = make_unit(cls, cls, first)
		for f in units[cls].fields:
			units[cls].scope.names[f.name]["carried"] = f.slot - first
	return units[cls]

# The unit of a pattern run from here. In an attack, its own copy: the
# attack's HP and clock are what it reads and stops
func pattern_unit(cls: String) -> Dictionary:
	var context: String = unit.get("context", unit.prefix if unit.has("bottom") else "")
	var key := "%s %s %s" % [cls, context, in_event]
	if not units.has(key):
		var u := make_unit(cls, cls + ("__in_" + context if context != "" else "") + ("__event" if in_event else ""), FIRST_LOCAL)
		u.kept = u.fields.size()
		u.is_event = in_event
		u.is_checked = unit.is_empty()   # only compiled for its mistakes
		if context != "":
			u.context = context
			if unit.has("is_shared"):
				u.is_shared = true
			u.bottom = unit.bottom
			u.has_clock = unit.get("has_clock", not classes[unit.cls].kind in StgLibrary.UNTIMED)
		units[key] = u
	return units[key]

# The label where a pattern starts, with some of its fields given ([{ name, x }]:
# its ECL, or "$0"-"$3" when it arrives as a parameter)
func pattern_label(cls: String, given: Array) -> String:
	var u := pattern_unit(cls)
	var key := "%s %s" % [u.prefix, given]
	if not entries.has(key):
		entries[key] = "%s__run%d" % [u.prefix, entries.size() + 1]
		queue.append(write_pattern_entry.bind(entries[key], u, given))
	return entries[key]

# Writes the start of a pattern: its fields, then its main
func write_pattern_entry(label: String, u: Dictionary, given: Array) -> void:
	var line: int = classes[u.cls].line
	begin_routine(u, u.cls, u.scope, "RET", u.is_event)
	emit(label + ":", line)
	write_fields(u, read_given(given, u.kept, line))
	write_engine_call(u, "main", line)
	emit("RET", line)
	if find_method(u.cls, "main").is_empty():
		err(line, "%s needs a void main() { }" % u.cls)
	for name in method_names(u.cls):   # even the ones nothing calls, for their mistakes
		method_label(u, find_method(u.cls, name)[0], name, u.is_event)

# The label that computes a point of a curve, with some of its fields given
# (like pattern_label). $32 is t, the fields come after it
func curve_label(cls: String, given: Array) -> String:
	var key := "%s curve" % cls
	if not units.has(key):
		units[key] = make_unit(cls, cls, FIRST_LOCAL + 1)
		units[key].kept = units[key].fields.size() + 1
		units[key].is_curve = true
	key = "%s %s" % [cls, given]
	if not entries.has(key):
		entries[key] = "%s__curve%d" % [cls, entries.size() + 1]
		queue.append(write_curve_entry.bind(entries[key], units[cls + " curve"], given))
	return entries[key]

# Writes a curve: its fields, then its get_point
func write_curve_entry(label: String, u: Dictionary, given: Array) -> void:
	var line: int = classes[u.cls].line
	var found := find_method(u.cls, "get_point")
	if found.is_empty():
		err(line, "%s needs a Point get_point(Angle t) { }" % u.cls)
		return
	var m: Dictionary = found[1]
	var first_line := out.size()
	begin_routine(u, found[0], u.scope, "RET")
	emit(label + ":", line)
	write_fields(u, read_given(given, u.kept, line, 1))
	if m.params.size() == 1:
		check_name(m.params[0].name, m.line)
		scope.names[m.params[0].name] = { "k": "var", "type": "Angle", "slot": FIRST_LOCAL, "routine": routine }
	returns = "Point"
	write_block(m.body)
	check_returns("get_point", m)
	emit("RET", m.line)
	check_curve_code(first_line, m.line)
	for name in method_names(u.cls):   # even the ones nothing calls, for their mistakes
		if name != "get_point":
			method_label(u, find_method(u.cls, name)[0], name)

# Checks that what was written since a line of the output only computes
func check_curve_code(first_line: int, line: int) -> void:
	var of_the_game := RegEx.create_from_string("\\$(?!RES2?\\b|LVL\\b)[A-Z]|\\$([12]?\\d|3[01])\\b|\\brand\\(|\\benemy_")
	for i in range(first_line, out.size()):
		var text: String = out[i].strip_edges()
		if text.ends_with(":"):
			continue
		if not text.begins_with("$") and not text.get_slice(" ", 0) in ["JMP", "CAL", "CAK", "RET", "REP", "END"]:
			err(ecl_lines[i], "a curve only computes its points: it can't wait, fire or change anything")
		elif of_the_game.search(text) != null:
			err(ecl_lines[i], "a curve only knows t and its settings: give it the rest when it's used, like Rose(size=this.hp * 1px)")

# The values given to a class, by name. The ones that came as parameters
# ("$0"...) are put aside first: the fields take their place.
# skipped: variables before these parameters (a curve's t)
func read_given(given: Array, kept: int, line: int, skipped := 0) -> Dictionary:
	var values := {}
	for g in given:
		values[g.name] = g.x
		if g.x.begins_with("$"):
			var number: int = g.x.substr(1).to_int()
			var slot := FIRST_LOCAL + kept + number
			values[g.name] = "$%d" % slot
			emit("$%d = $%d" % [slot, (FIRST_LOCAL if kept > 0 else 0) + skipped + number], line)
			free_slots.erase(slot)
	return values

# A call of a method of the unit being written
func method_call(label: String, args: Array) -> String:
	return StgCalls.ecl_call(["CAK", unit.kept, label] if unit.kept > 0 else ["CAL", label], args)

# The label of a unit's method; writes the method later, the first time.
# from: the class whose version it is (find_method)
func method_label(u: Dictionary, from: String, name: String, event := false) -> String:
	var label := "%s__%s" % [u.prefix, name]
	if find_method(u.cls, name)[0] != from:
		label += "__of_" + from   # super
	if not u.done.has(label):
		u.done[label] = true
		queue.append(write_method.bind(u, from, name, label, event))
	return label

# The same, as a label that runs on its own (a thread)
func thread_label(u: Dictionary, name: String, event := false) -> String:
	var found := find_method(u.cls, name)
	var label := method_label(u, found[0], name, event)
	var thread := label + "__thread"
	if not u.done.has(thread):
		u.done[thread] = true
		queue.append(write_thread.bind(thread, label, 0 if event else found[1].params.size(), found[1].line))
	return thread

# Writes a method started on its own: called, then over
func write_thread(thread: String, label: String, params: int, line: int) -> void:
	emit(thread + ":", line)
	emit(StgCalls.ecl_call(["CAL", label], range(params).map(func(i): return "$%d" % (FIRST_LOCAL + i))), line)
	emit("TEN", line)

# Starts a method or hook: its own variables, nothing known yet
func begin_routine(u: Dictionary, from: String, parent: Dictionary, end: String, event := false) -> void:
	routine += 1
	unit = u
	owner = from
	scope = { "names": {}, "up": parent }
	ending = end
	in_event = event
	free_slots = range(FIRST_LOCAL + u.kept, EnemyState.VAR_COUNT)
	if event and not u.has("is_event"):
		# $32-$36 hold what the engine says about the bullet: keep the ones it reads
		var text := ""
		for c in parents(u.cls):
			text += str(classes[c].methods.get("on_burst", {})) + str(classes[c].methods.get("on_bounce", {})) + str(classes[c].methods.get("on_death", {})) + str(classes[c].methods.get("on_touch", {}))
		for value in StgLibrary.BULLET_VALUES:
			var slot: String = StgLibrary.BULLET_VALUES[value][1].substr(1)
			if slot.is_valid_int() and text.contains("\"%s\"" % value):
				free_slots.erase(slot.to_int())
		for f in u.fields:
			free_slots.erase(f.slot)
	loops = []
	stops = []
	temps = []
	returns = ""
	style_now = ""
	method_now = ""

# Writes a method
func write_method(u: Dictionary, from: String, name: String, label: String, event: bool) -> void:
	var m := method_of(from, name)
	var first_line := out.size()
	begin_routine(u, from, u.scope if from != "" else u.function_scope, "RET", event)
	method_now = name
	if event and name == "on_touch":
		if not m.params.is_empty():
			check_name(m.params[0].name, m.line)
			scope.names[m.params[0].name] = { "k": "other", "cls": m.params[0].type, "routine": routine }
	else:
		for p in m.params.slice(0, MAX_PARAMS):
			declare_local(p.name, p.type, m.line)
	emit(label + ":", m.line)
	returns = "" if m.type == "void" else m.type
	write_block(m.body)
	check_returns(name, m)
	emit("RET", m.line)
	if u.has("is_curve"):
		check_curve_code(first_line, m.line)
	if name == StgLibrary.DRAW_HOOK:
		check_drawing_code(first_line, m.line)
	if name == StgLibrary.MOVE_HOOK and can_wait(m.body, {}, false):
		err(m.line, "on_player_move runs again every frame: it can't wait")

# on_draw only reads the game: it can't wait, act or change a field
func check_drawing_code(first_line: int, line: int) -> void:
	var changes := RegEx.create_from_string("^\\$([12]?\\d|3[01]) |\\brand\\(|\\bclear_\\w+\\(|\\$RANG\\b")
	for i in range(first_line, out.size()):
		var text: String = out[i].strip_edges()
		if text.ends_with(":"):
			continue
		if not text.begins_with("$") and not text.get_slice(" ", 0) in ["JMP", "RET", "REP", "END", "DRL", "DRC", "DRB", "DTB", "DRS", "DRT"]:
			err(ecl_lines[i], "on_draw only draws (%s): it can't wait, act or call other methods" % ", ".join(StgLibrary.DRAWING))
		elif changes.search(text) != null:
			err(ecl_lines[i], "on_draw can't change the game: no fields, no random numbers")

# A method with a type gives back a value whatever happens in it
func check_returns(name: String, m: Dictionary) -> void:
	if m.type != "void" and not always_returns(m.body):
		err(m.line, "%s has to give back a value in every case: end it with return ...;" % name)

# Test for code that can't reach its end without a return
func always_returns(body: Array) -> bool:
	for node in body:
		match node.n:
			"return":
				return true
			"block", "stop", "mirrored":
				if always_returns(node.body):
					return true
			"if":
				if always_returns(node.body) and always_returns(node.other):
					return true
			"switch":
				if node.cases.any(func(c): return c.is_default) \
						and node.cases.all(func(c): return always_returns(c.body) and not has_break(c.body)):
					return true
			"forever":
				if not has_break(node.body):
					return true
	return false

# Writes an on_hp block
func write_hook(hook: Dictionary) -> void:
	begin_routine(hook.unit, hook.owner, hook.scope, "TEN")
	emit(hook.label + ":", hook.line)
	if hook.is_phase:
		attack_writer.write_phase_start(hook.line)
	if hook.stops_rest:
		attack_writer.write_clock(hook.line)   # an attack's: it was stopped with the rest
	write_block(hook.body)
	emit("TEN", hook.line)

# ---------------------------------------------------------------------------
# Entries: where the script of an enemy, a boss or a stage starts
# ---------------------------------------------------------------------------

# The label where a class starts, with some of its fields and settings given
# ([{ name, x }]: its ECL, or "$0"-"$3" when it arrives as a parameter).
# first: the start of the file (nobody gives it its HP)
func entry_label(cls: String, given: Array, first := false) -> String:
	if classes[cls].kind in StgLibrary.ATTACKS:
		cls = lone_attack(cls)
	var key := "%s %s %s" % [cls, given, first]
	if not entries.has(key):
		entries[key] = "%s__new%d" % [cls, entries.size() + 1]
		queue.append(write_entry.bind(entries[key], cls, given, first))
	return entries[key]

# An attack played alone: a boss that only has it
func lone_attack(cls: String) -> String:
	var name := cls + "__boss"
	if not classes.has(name):
		var line: int = classes[cls].line
		var bars := { "n": "list", "line": line, "items": [{ "n": "name", "path": cls, "line": line }] }
		classes[name] = { "name": name, "parent": "Boss", "kind": "Boss", "fields": [], "methods": {}, "line": line,
				"settings": { "bars": { "value": bars, "line": line } } }
	return name

# Writes the start of an enemy, boss or stage
func write_entry(label: String, cls: String, given: Array, first: bool) -> void:
	var line: int = classes[cls].line
	var kind: String = classes[cls].kind
	var u := unit_of(cls)
	begin_routine(u, cls, u.scope, "TEN")
	emit(label + ":", line)
	write_kinds(cls, line)
	var values := read_given(given, 0, line)
	write_fields(u, values)
	if not kind in ["Stage", "BossTeam"]:
		for name in ["look", "radius", "portrait", "health_bar", "bar_style"]:
			if not values.has(name) and not get_setting(cls, name).is_empty():
				values[name] = setting_value(cls, name).x
		if kind == "Entity" and not values.has("look"):
			values["look"] = "-1"   # nothing is drawn, unless it's solid
		if values.has("look") or values.has("radius"):
			emit("ELK %s %s" % [values.get("look", setting_value(cls, "look").x), values.get("radius", "-1")], line)
		if values.has("portrait"):
			emit("EPO " + values.portrait, line)
		if values.has("health_bar") or values.has("bar_style"):
			emit("EHB %s %s" % [values.get("health_bar", setting_value(cls, "health_bar").x), values.get("bar_style", "0")], line)
		write_movement([cls], values, line)
	match kind:
		"Item":
			emit("ERO 2", line)
			if not find_method(cls, "on_collect").is_empty():
				emit("ETC " + thread_label(u, "on_collect"), line)
			write_bounce(u, line)
		"Enemy", "Entity":
			if kind == "Entity":
				emit("ERO 1", line)
			write_body(u, line)
			if not find_method(cls, "on_shot").is_empty():
				emit("ESH " + thread_label(u, "on_shot"), line)
			if first and setting_value(cls, "hp").x != "0":
				emit("EHP %s" % setting_value(cls, "hp").x, line)
			write_drops(cls, values, line)
			if not find_method(cls, "on_death").is_empty():
				emit("EDT " + thread_label(u, "on_death"), line)
		"Boss":
			var name: String = values.get("name", text_setting(cls, "name"))
			if name != "":
				emit("ENA " + name, line)
			write_body(u, line)
			write_engine_call(u, "on_start", line)
			attack_writer.write_team_wait(line)
			emit("JMP %s__bar1" % u.prefix, line)
			if not u.done.has("bars"):
				u.done["bars"] = true
				queue.append(attack_writer.write_bars.bind(cls))
			return
		"BossTeam":
			attack_writer.write_team(u, line)
			return
	write_player_reactions(u, line)
	write_engine_call(u, "main", line)
	emit("TEN", line)

# Says which of the classes the script looks for an enemy is (find_nearest...)
func write_kinds(cls: String, line: int) -> void:
	var bits := 0
	for c in kinds_of(cls):
		bits |= searched.get(c, 0)
	if bits != 0:
		emit("EKI %d" % bits, line)
	if tests_kinds:
		emit("ECN %d" % class_number(cls), line)

# A class as a number, to start its own version of a method (write_start_order)
func class_number(cls: String) -> int:
	return classes.keys().find(cls) + 1

# Gives a unit's fields their first values
func write_fields(u: Dictionary, values := {}) -> void:
	for f in u.fields:
		if not values.has(f.name):
			var changed := get_setting(u.cls, f.name)   # turn = 3deg; in a class that extends it
			var v := evaluator.eval_as(f.type, changed.value if not changed.is_empty() else f.value)
			need(f.type, v, changed.line if not changed.is_empty() else f.line, f.name)
			values[f.name] = v.x
		emit("$%d = %s" % [f.slot, values[f.name]], f.line)
		free_temps(0)
	for list in u.lists:
		evaluator.fill_array(list[0], list[1])

# What touching it does: on_touch, and what's solid
func write_body(u: Dictionary, line: int) -> void:
	if not find_method(u.cls, "on_touch").is_empty():
		emit("ETC " + thread_label(u, "on_touch"), line)
	write_bounce(u, line)
	if not get_setting(u.cls, "solid_size").is_empty():
		var size := setting_value(u.cls, "solid_size")
		emit("EWA %s %s" % [size.x, size.y], line)

# on_bounce
func write_bounce(u: Dictionary, line: int) -> void:
	if not find_method(u.cls, "on_bounce").is_empty():
		emit("MBE " + thread_label(u, "on_bounce"), line)

# How it moves (StgLibrary.MOVEMENT): what the first of these classes says, or
# else the next one (an attack, then its boss). values: given when it comes in.
# always: also when nothing is said, to forget the last attack's
func write_movement(from: Array, values: Dictionary, line: int, always := false) -> void:
	var v := {}
	var said := {}
	for p in StgLibrary.signature(StgLibrary.MOVEMENT):
		var name: String = p.name
		v[name] = p.default
		if values.has(name):
			v[name] = values[name]
			said[name] = true
			continue
		for cls in from:
			if not get_setting(cls, name).is_empty():
				v[name] = setting_value(cls, name).x
				said[name] = true
				break
	var has := func(names: Array) -> bool: return always or names.any(func(n): return said.has(n))
	if has.call(["acceleration", "acceleration_time", "turn", "turn_time", "max_speed"]):
		emit("MST %s %s %s %s %s" % [v.acceleration, v.acceleration_time, v.turn, v.turn_time, v.max_speed], line)
	if has.call(["gravity", "gravity_angle"]):
		emit("MGR %s %s" % [v.gravity, v.gravity_angle], line)
	if has.call(["bounces", "wraps"]):
		emit("MWL %s %s %s" % ["WRAP" if said.has("wraps") else "BOUNCE", v.walls, v.wraps if said.has("wraps") else v.bounces], line)
	if has.call(["hits_walls"]):
		emit("MHW " + v.hits_walls, line)

# Test for a setting of how things move, in a class
func sets_movement(cls: String) -> bool:
	return StgLibrary.signature(StgLibrary.MOVEMENT).any(func(p): return not get_setting(cls, p.name).is_empty())

# What an enemy drops, if the class says it
func write_drops(cls: String, values: Dictionary, line: int) -> void:
	var names := ["power_items", "point_items", "life_pieces"]
	if names.any(func(n): return values.has(n) or not get_setting(cls, n).is_empty()):
		emit("EIT " + " ".join(names.map(func(n): return values[n] if values.has(n) else setting_value(cls, n).x)), line)

# on_player_hit, on_player_bomb and on_graze: each runs at the same time as
# the rest, when it happens
func write_player_reactions(u: Dictionary, line: int) -> void:
	var moves := find_method(u.cls, StgLibrary.MOVE_HOOK)
	if not moves.is_empty():
		var label := method_label(u, moves[0], StgLibrary.MOVE_HOOK, false)
		if not u.done.has(label + "__loop"):
			u.done[label + "__loop"] = true
			queue.append(write_move_loop.bind(label, line))
		emit("PCT 0\nTGO %s__loop" % label, line)
	if not find_method(u.cls, StgLibrary.DRAW_HOOK).is_empty():
		emit("EDW " + thread_label(u, StgLibrary.DRAW_HOOK), line)
	for k in ECLNames.PlayerEvents.size():
		if not find_method(u.cls, StgLibrary.COMMON_METHODS[k]).is_empty():
			emit("EPL %s %s" % [ECLNames.PlayerEvents.keys()[k], thread_label(u, StgLibrary.COMMON_METHODS[k])], line)

# on_player_move: every frame
func write_move_loop(label: String, line: int) -> void:
	emit("%s__loop:\nCAL %s\nPAU 1\nJMP %s__loop" % [label, label, label], line)

# Calls one of the methods the engine knows, if the class has it
func write_engine_call(u: Dictionary, name: String, line: int) -> void:
	var found := find_method(u.cls, name)
	if not found.is_empty():
		emit(method_call(method_label(u, found[0], name, u.get("is_event", false)), []), line)

# ---------------------------------------------------------------------------
# Statements
# ---------------------------------------------------------------------------

# Writes statements in their own scope
func write_block(body: Array) -> void:
	scope = { "names": {}, "up": scope }
	for node in body:
		write(node)
	close_scope()

# Leaves a scope: its variables are free again
func close_scope() -> void:
	for name in scope.names:
		var entry: Dictionary = scope.names[name]
		if entry.k == "var" and entry.routine == routine and not entry.has("is_known"):
			free_slots.append(entry.slot)
	free_slots.sort()
	scope = scope.up

# Declares a variable of the function
func declare_local(name: String, type: String, line: int) -> int:
	check_name(name, line)
	if scope.names.has(name):
		err(line, "%s is already declared" % name)
	if free_slots.is_empty():
		err(line, "too many variables at once here (%d at most, parameters included): split the method, or use fields" % EnemyState.LOCAL_VARS)
		return FIRST_LOCAL
	var slot: int = free_slots.pop_front()
	scope.names[name] = { "k": "var", "type": type, "slot": slot, "routine": routine }
	return slot

# A variable for a value of the statement being written
func new_temp(line: int) -> String:
	if free_slots.is_empty():
		err(line, "too many variables and calls at once here: split this line, or the method")
		return "$%d" % FIRST_LOCAL
	temps.append(free_slots.pop_front())
	return "$%d" % temps[-1]

# Frees the ones after the first `kept`
func free_temps(kept: int) -> void:
	while temps.size() > kept:
		free_slots.append(temps.pop_back())
	free_slots.sort()

# Test for a boss's field that this code can't use: boss.phase in one of its attacks
func is_hidden_in_boss(node: Dictionary) -> bool:
	var path: String = node.get("path", "")
	if not path.begins_with("boss.") or not unit.has("boss"):
		return false
	var field := visibility.find(unit.boss, path.get_slice(".", 1), "fields", node.line)
	if field.get("hidden", "") == "" or StgLibrary.ENEMY_VALUES.has(path.get_slice(".", 1)):
		return false
	err(node.line, field.hidden)
	return true

# Writes one statement
func write(node: Dictionary) -> void:
	if is_hidden_in_boss(node):
		return
	var kept := temps.size()
	write_statement(node)
	free_temps(kept)

# The same, its values still in their variables
func write_statement(node: Dictionary) -> void:
	match node.n:
		"block": write_block(node.body)
		"var": write_variable(node)
		"const": declare_constant(node)
		"assign": write_assign(node)
		"set_item": evaluator.write_set_item(node)
		"next_enemy":   # for ... in find_all()
			var one := evaluator.eval_name(node)
			emit("%s = next_enemy(%d, %s)" % [one.x, node.bits, one.x], node.line)
		"if": write_if(node)
		"switch": write_switch(node)
		"while", "for", "forever", "repeat": write_loop(node)
		"options": write_options(node)
		"each": write_each(node)
		"mirrored": write_mirrored(node)
		"break", "continue": write_jump(node)
		"return": write_return(node)
		"stop": write_stop(node)
		"hook": write_hook_start(node)
		"call": call_writer.write_call(node)

# return; or return value;
func write_return(node: Dictionary) -> void:
	var line: int = node.line
	var text := ending
	if returns == "":
		if not node.value.is_empty():
			err(line, "a void method doesn't give back a value: start it with the value's type, like Length height() { return 3px; }")
	elif node.value.is_empty():
		err(line, "return needs a value here: %s" % wanted_text(returns))
	else:
		var v := evaluator.eval_as(returns, node.value)
		need(returns, v, line, "return")
		if side == Side.ENEMY:
			text = "RET " + v.x + (" " + v.get("y", "0") if returns == "Point" else "")
		else:
			for k in result_slots.size():
				emit("%s = %s" % [result_slots[k], v.x if k == 0 else v.get("y", "0")], line)
	for s in stops:
		emit(s.off, line)
	emit(text, line)

# type name = value;
func write_variable(node: Dictionary) -> void:
	if evaluator.is_changing_list(node):
		if scope.names.has(node.name):
			err(node.line, "%s is already declared" % node.name)
		var list := evaluator.make_array(node, false)
		evaluator.fill_array(list, node)
		scope.names[node.name] = list
		return
	if node.type in OBJECT_TYPES or node.list:
		declare_constant(node)
		return
	if node.type == "Point":
		write_point_variable(node)
		return
	var type := var_type(node.type, node.line)
	var v := evaluator.eval_as(type, node.value)   # before the name exists: int a = a; is an error
	need(type, v, node.line, node.name)
	var slot := declare_local(node.name, type, node.line)
	emit("$%d = %s" % [slot, v.x], node.line)

# point name = value; two variables, name.x and name.y
func write_point_variable(node: Dictionary) -> void:
	var v := evaluator.eval_as("Point", node.value)
	need("Point", v, node.line, node.name)
	check_name(node.name, node.line)
	if scope.names.has(node.name):
		err(node.line, "%s is already declared" % node.name)
	var x := declare_local(node.name + ".x", "Length", node.line)
	var y := declare_local(node.name + ".y", "Length", node.line)
	scope.names[node.name] = { "k": "Point", "type": "Point", "x": x, "y": y, "routine": routine }
	write_point(scope.names[node.name], v, node.line)

# Gives a point to a variable
func write_point(entry: Dictionary, v: Dictionary, line: int) -> void:
	if v.t != "Point":
		return
	var y: String = v.y
	if y.contains("$%d" % entry.x):   # p = (p.y, p.x): its y needs the x before it changes
		y = new_temp(line)
		emit("%s = %s" % [y, v.y], line)
	emit("$%d = %s" % [entry.x, v.x], line)
	emit("$%d = %s" % [entry.y, y], line)

# name = value; name += value;
func write_assign(node: Dictionary) -> void:
	var entry := find_name(node.path)
	if entry.is_empty() and write_enemy_field(node):
		return
	if entry.is_empty() and side == Side.ENEMY and StgLibrary.SETTABLE.has(node.path):
		var v := assigned_value(node, evaluator.eval_name(node))
		emit("%s %s" % [StgLibrary.SETTABLE[node.path], v.x], node.line)
		return
	if entry.is_empty():
		if node.path in ["this.hp", "boss.hp"]:
			err(node.line, "%s can only be read: use set_hp(...)" % node.path)
		elif not value_rule(node.path).is_empty() or StgLibrary.VALUES.has(node.path):
			err(node.line, "%s can only be read" % node.path)
		else:
			err(node.line, "unknown variable %s%s (a new one needs its type: int %s = ...;)" % [node.path, did_you_mean(node.path, names_in_scope()), node.path])
		return
	if entry.k != "var" and entry.k != "Point":
		err(node.line, "%s can't change: it's %s" % [node.path, "a list" if entry.k == "list" else "not a variable"])
		return
	if entry.routine != -1 and entry.routine != routine:
		err(node.line, other_routine_message(node.path))
		return
	if entry.k == "Point":
		write_point(entry, assigned_value(node, evaluator.eval_name(node)), node.line)
		return
	var v := assigned_value(node, { "t": entry.type, "x": "$%d" % entry.slot, "c": false })
	emit("$%d = %s" % [entry.slot, v.x], node.line)
	if entry.has("carried"):   # a bullet's field: its next events see it too
		emit("BVS %d $%d" % [entry.carried, entry.slot], node.line)

# The value an assignment gives to a variable, whose value now is `before`
func assigned_value(node: Dictionary, before: Dictionary) -> Dictionary:
	var v: Dictionary
	if node.value.n == "one":   # ++ and --: one of its unit
		v = { "t": before.t, "x": "1", "c": true }
		if not before.t in ["int", "Frames"]:
			err(node.line, "++ and -- are for int and frames variables")
	else:
		v = evaluator.eval_as(before.t, node.value)
	if node.op != "=":
		v = evaluator.binary(node.op[0], before, v, node.line)
	need(before.t, v, node.line, node.path)
	return v

# left.anger = 3; the field of an enemy kept in a variable. False if it isn't one
func write_enemy_field(node: Dictionary) -> bool:
	var other := evaluator.enemy_before_dot(node.path, node.line)
	if other.is_empty():
		return false
	var member: String = node.path.get_slice(".", node.path.get_slice_count(".") - 1)
	var field := evaluator.enemy_field(other, member, node.line)
	if field.is_empty():
		if StgLibrary.ENEMY_VALUES.has(member) and evaluator.hidden_member(other, member, node.line) == "":
			err(node.line, "%s can only be read%s" % [node.path, ": use %s(...)" % node.path.replace(".hp", ".set_hp") if member == "hp" else ""])
		else:
			evaluator.no_enemy_member(other, member, node.line)
		return true
	var v := assigned_value(node, { "t": field.type, "x": "enemy_var(%s, %d)" % [other.x, field.slot], "c": false })
	emit("EOR %s\n$%d = %s" % [other.x, field.slot, v.x], node.line)
	return true

# if (test) body else other
func write_if(node: Dictionary) -> void:
	var test := evaluator.condition(node.test)
	var other := new_label("else")
	var before := style_now
	emit("JMP %s %s" % [other, StgExpressions.negate(test)], node.line)
	scope = { "names": evaluator.known_kinds(node.test, node.body), "up": scope }
	write_block(node.body)
	close_scope()
	var after_body := style_now
	style_now = before
	if node.other.is_empty():
		emit(other + ":", node.line)
	else:
		var done := new_label("endif")
		emit("JMP " + done, node.line)
		emit(other + ":", node.line)
		write_block(node.other)
		emit(done + ":", node.line)
	if style_now != after_body:
		style_now = ""

# switch (value) { case A: ... }: one jump per value, then the cases one after
# the other, each leaving the switch at its end
func write_switch(node: Dictionary) -> void:
	var line: int = node.line
	var kept := temps.size()
	var v := evaluator.eval(node.value)
	if not v.x.is_valid_int() and not v.x.trim_prefix("$").is_valid_ascii_identifier() and not v.x.trim_prefix("$").is_valid_int():
		var once := new_temp(line)   # a calculation: done once
		emit("%s = %s" % [once, v.x], line)
		v = { "t": v.t, "x": once, "c": false }
	var out_label := new_label("endswitch")
	var other := out_label
	var labels := []
	var seen := {}
	for c in node.cases:
		var label := new_label("case")
		labels.append(label)
		if c.is_default:
			other = label
			continue
		for value in c.values:
			var wanted := evaluator.eval(value)
			var test := evaluator.binary("==", v, wanted, c.line)
			if test.t == "?":
				continue
			if not wanted.c:
				err(c.line, "a case needs a fixed value: use if for the ones that change")
			var known: String = StgExpressions.join("%", wanted.x, str(GameBoard.ANGLE_UNIT)) if v.t == "Angle" else wanted.x   # 360deg is 0deg
			if wanted.c and seen.has(known):
				err(c.line, "this value already has a case")
			seen[known] = true
			emit("JMP %s %s" % [label, test.x], line)
	emit("JMP " + other, line)
	free_temps(kept)

	var before := style_now
	var here := { "out": out_label, "styles": [], "is_switch": true }
	if other == out_label:
		here.styles.append(before)
	loops.append(here)
	for k in labels.size():
		style_now = before
		emit(labels[k] + ":", node.cases[k].line)
		write_block(node.cases[k].body)
		here.styles.append(style_now)
		if k < labels.size() - 1:
			emit("JMP " + out_label, node.cases[k].line)
	loops.pop_back()
	emit(out_label + ":", line)
	style_now = before if here.styles.all(func(s): return s == before) else ""

# The four loops. REP / END when nothing leaves the loop early (cheaper),
# labels and jumps otherwise
func write_loop(node: Dictionary) -> void:
	var line: int = node.line
	var endless: bool = node.n == "forever" or (node.n != "repeat" and is_always_true(node.test))
	if node.has("every"):
		var time := evaluator.eval(node.every)
		need("Frames", time, line, "every")
		if time.x.is_valid_int() and time.x.to_int() <= 0 and time.t != "?":
			err(line, "every needs a time of 1f or more")
	elif endless and not can_wait(node.body, {}, true):
		err(line, "this loop never waits, so it would freeze the game: add a wait(...) inside")
	scope = { "names": {}, "up": scope }
	var plain: bool = node.n in ["forever", "repeat"] and not has_break(node.body)
	var loop := { "out": new_label("out"), "next": new_label("next"), "top": new_label("top"), "styles": [] }
	var counter := ""
	if node.n == "for":
		if not node.first.is_empty():
			write(node.first)
		if not node.step.is_empty() and not node.step.n in ["assign", "next_enemy"]:
			err(line, "the last part of for changes a variable, like i++")
	if node.n == "repeat":
		var count := evaluator.eval(node.count)
		need("int", count, line, "repeat")
		if plain:
			emit("REP %s" % count.x, line)
		else:
			counter = "$%d" % declare_local("(repeat)", "int", line)
			emit("%s = %s" % [counter, count.x], line)
	elif plain:
		emit("REP", line)
	if not plain:
		emit(loop.top + ":", line)
		if counter != "":
			emit("JMP %s (%s <= 0)" % [loop.out, counter], line)
		elif not endless:
			emit("JMP %s %s" % [loop.out, StgExpressions.negate(evaluator.condition(node.test))], line)

	# The body starts with the style its last turn left. First guess: the one
	# set before the loop. If the body changes it, write it again assuming nothing
	if node.n == "for" and not method_calls(node.step).is_empty():
		style_now = ""   # a method called between two turns may change it
	var before := style_now
	var saved := [out.size(), ecl_lines.size(), hooks.size()]
	loops.append(loop)
	write_block(node.body)
	if before != "" and (style_now != before or loop.styles.any(func(s): return s != before)):
		out.resize(saved[0])
		ecl_lines.resize(saved[1])
		hooks.resize(saved[2])
		style_now = ""
		write_block(node.body)
		before = ""
	loops.pop_back()
	style_now = before

	emit(loop.next + ":", line)
	if node.has("every") and fits("Frames", evaluator.eval(node.every)):
		write({ "n": "call", "path": "wait", "args": [{ "name": "", "value": node.every }], "line": line })
	if plain:
		emit("END", line)
	else:
		if counter != "":
			emit("%s = (%s - 1)" % [counter, counter], line)
		elif node.n == "for" and not node.step.is_empty():
			write(node.step)
		emit("JMP " + loop.top, line)
		emit(loop.out + ":", line)
	close_scope()

# for (Option option in Player.options): a loop over their numbers
func write_options(node: Dictionary) -> void:
	var line: int = node.line
	if side == Side.ENEMY:
		err(line, "Player.options is for shot types and bombs")
		return
	var index := "%s.index" % node.name
	scope = { "names": {}, "up": scope }
	check_name(node.name, line)
	scope.names[node.name] = { "k": "option", "slot": 0 }
	write_loop({ "n": "for", "line": line, "body": node.body, "option": node.name,
		"first": { "n": "var", "type": "int", "list": false, "name": index, "value": { "n": "number", "v": 0.0, "unit": "", "t": "0", "line": line }, "line": line },
		"test": { "n": "binary", "op": "<", "a": { "n": "name", "path": index, "line": line }, "b": { "n": "name", "path": "Player.option_count", "line": line }, "line": line },
		"step": { "n": "assign", "path": index, "op": "+=", "value": { "n": "one", "line": line }, "line": line } })
	close_scope()

# for (Color c in rainbow), for (angle a in circle(60)): a loop with a hidden
# counter, the variable gets its value at each turn
func write_each(node: Dictionary) -> void:
	var line: int = node.line
	var over: Dictionary = node.over
	var index: String = node.name + ".index"
	var i := { "n": "name", "path": index, "line": line }
	var count: Dictionary
	var value: Dictionary
	scope = { "names": {}, "up": scope }
	if over.get("n") == "call" and over.path == "circle":
		var given := call_writer.bind_nodes("int amount, Angle start_angle=0", over.args, line, "circle")
		if not given.has("amount"):
			err(line, "circle needs how many angles: circle(60)")
			given.amount = { "n": "number", "v": 1.0, "unit": "", "t": "1", "line": line }
		for name in given:   # read once, before the loop
			if given[name].n != "number":
				var kept: String = "%s.%s" % [node.name, name]
				write({ "n": "var", "type": "int" if name == "amount" else "Angle", "list": false, "name": kept, "value": given[name], "line": line })
				given[name] = { "n": "name", "path": kept, "line": line }
		count = given.amount
		value = { "n": "binary", "op": "/", "line": line, "b": count, "a": { "n": "binary", "op": "*", "line": line, "a": i,
				"b": { "n": "number", "v": 360.0, "unit": "deg", "t": "360deg", "line": line } } }
		if given.has("start_angle"):
			value = { "n": "binary", "op": "+", "line": line, "a": value, "b": given.start_angle }
	elif over.get("n") == "call" and over.path == "find_all":   # from each enemy to the next
		var cls := evaluator.searched_class(over)
		var type := "Enemy" if cls in ["", "Enemy"] else enemy_type(cls)
		var bits: int = searched.get(cls, 0)
		need(var_type(node.type, line), { "t": type, "x": "0" }, line, node.name)
		write_loop({ "n": "for", "line": line, "body": node.body,
			"first": { "n": "var", "type": node.type, "list": false, "name": node.name, "line": line,
					"value": { "n": "ecl", "v": { "t": type, "x": "next_enemy(%d, 0)" % bits, "c": false }, "line": line } },
			"test": { "n": "binary", "op": "!=", "a": { "n": "name", "path": node.name, "line": line }, "b": { "n": "name", "path": "null", "line": line }, "line": line },
			"step": { "n": "next_enemy", "path": node.name, "bits": bits, "line": line } })
		close_scope()
		return
	elif over.get("n") == "name" and evaluator.find_list_entry(over.path).get("k") == "array":
		var list := evaluator.find_list_entry(over.path)
		if not evaluator.can_use(list, over.path, line):
			close_scope()
			return
		if list.holds != 0:
			emit("ARP %d %d" % [list.number, list.holds], line)
		count = { "n": "ecl", "v": { "t": "int", "x": "list_size(%d)" % list.number, "c": false }, "line": line }
		value = { "n": "index", "path": over.path, "index": i, "member": "", "line": line }
	elif over.get("n") == "name" and find_name(over.path.trim_prefix("this.")).get("k") == "list":
		count = { "n": "name", "path": over.path + ".length", "line": line }
		value = { "n": "index", "path": over.path, "index": i, "member": "", "line": line }
	else:
		err(line, "for ... in goes over a list, circle(60), find_all(Fairy), or Player.options")
		close_scope()
		return
	write_loop({ "n": "for", "line": line,
		"first": { "n": "var", "type": "int", "list": false, "name": index, "value": { "n": "number", "v": 0.0, "unit": "", "t": "0", "line": line }, "line": line },
		"test": { "n": "binary", "op": "<", "a": i, "b": count, "line": line },
		"step": { "n": "assign", "path": index, "op": "+=", "value": { "n": "one", "line": line }, "line": line },
		"body": [{ "n": "var", "type": node.type, "list": false, "name": node.name, "value": value, "line": line }] + node.body })
	close_scope()

# mirrored { }: each shot of the block is also fired flipped left to right
func write_mirrored(node: Dictionary) -> void:
	if side != Side.ENEMY:
		err(node.line, "mirrored is for enemies")
		return
	emit("MIR 1", node.line)
	stops.append({ "loops": loops.size(), "off": "MIR 0" })
	write_block(node.body)
	stops.pop_back()
	emit("MIR 0", node.line)

# break; continue;
func write_jump(node: Dictionary) -> void:
	var at := loops.size() - 1
	while at >= 0 and node.n == "continue" and loops[at].has("is_switch"):   # break leaves a switch, continue doesn't
		at -= 1
	if at < 0:
		err(node.line, "%s only works inside a loop%s" % [node.n, " or a switch" if node.n == "break" else ""])
		return
	for s in stops:
		if s.loops > at:
			emit(s.off, node.line)   # it leaves the stop_time or mirrored block too
	loops[at].styles.append(style_now)
	emit("JMP " + (loops[at].out if node.n == "break" else loops[at].next), node.line)

# stop_time { }: time stands still while the block runs
func write_stop(node: Dictionary) -> void:
	if side != Side.ENEMY:
		err(node.line, "a shot or a bomb can't stop time")
		return
	if stops.any(func(s): return s.off == "STP 0"):
		err(node.line, "time is already stopped here")
	var values := call_writer.bind("int player=1", node.args, node.line, "stop_time")
	emit("STP 1 %s" % values.player, node.line)
	stops.append({ "loops": loops.size(), "off": "STP 0" })
	write_block(node.body)
	stops.pop_back()
	emit("STP 0", node.line)

# on_hp(500) { }: registers the block, written later on its own
func write_hook_start(node: Dictionary) -> void:
	if not StgLibrary.HOOKS.has(node.path):
		err(node.line, "unknown block %s%s" % [node.path, did_you_mean(node.path, StgLibrary.HOOKS.keys())])
		return
	var kind: String = classes[unit.cls].kind
	var args: Array = node.args
	if node.path == "on_message":
		if side != Side.ENEMY or in_event or kind == "Boss" or kind in StgLibrary.PATTERNS:
			err(node.line, "on_message is for enemies, attacks and stages")
			return
	elif node.path == "on_time_left":
		if side != Side.ENEMY or in_event or kind in StgLibrary.UNTIMED or not kind in StgLibrary.ATTACKS:
			err(node.line, "on_time_left is for the attacks of a boss that have a time")
			return
	elif node.path == "on_phase" and (side != Side.ENEMY or in_event or kind != "FinalCard"):
		err(node.line, "on_phase is for a FinalCard: class Name : FinalCard (on_hp changes any other attack)")
		return
	elif side != Side.ENEMY or in_event or kind == "TimeoutCard" or not kind in ["Enemy", "Entity"] + StgLibrary.ATTACKS:
		err(node.line, "%s is for enemies and the attacks of a boss that can be shot%s" % [node.path, " (a pattern leaves that to what runs it)" if kind in StgLibrary.PATTERNS else ""])
		return
	if node.path == "on_phase":
		unit.phases = unit.get("phases", 1) + 1
		if unit.phases > StgLibrary.MAX_PHASES:
			err(node.line, "a final card has %d phases at most, its main included" % StgLibrary.MAX_PHASES)
			return
	if node.path in ["on_hp", "on_phase"] and args.size() == 1 and args[0].value.get("unit", "") == "%":   # on_hp(50%)
		var full: String = setting_value(unit.cls, "hp").x if unit.has("bottom") else "$MAXHP"
		args = [{ "name": "", "value": { "n": "ecl", "v": { "t": "int", "x": StgExpressions.join("/", StgExpressions.join("*", full, str(int(args[0].value.v))), "100"), "c": false } } }]
	var rule: Array = StgLibrary.HOOKS[node.path]
	var values := call_writer.bind(rule[0], args, node.line, node.path)
	var label := new_label("hook")
	values["label"] = label
	if values.has("message"):
		values.message = message_number(values.message, node.line, awaited)
	if values.has("hp"):
		values["hp"] = StgExpressions.join("+", unit.get("bottom", "0"), values.hp)   # in an attack: its own HP
	emit(rule[1].format(values), node.line)
	hooks.append({ "label": label, "body": node.body, "scope": scope, "line": node.line, "unit": unit, "owner": owner, "stops_rest": node.path != "on_message", "is_phase": node.path == "on_phase" })

# The number of a message: the same in every script
func message_number(message: String, line: int, list: Dictionary) -> String:
	list[message] = line
	return str(message.hash() & 0x3FFFFFFF)

# The messages waited for that nothing sends: a typo
func check_messages() -> void:
	for message in awaited:
		if not sent.has(message):
			err(awaited[message], "nothing sends \"%s\"%s" % [message, did_you_mean(message, sent.keys())])

# The sections restart_from goes back to that no section() names: a typo
func check_sections() -> void:
	for name in restarts:
		if not sections.has(name):
			err(restarts[name], "the stage has no section \"%s\"%s" % [name, did_you_mean(name, sections.keys())])

# ---------------------------------------------------------------------------
# Questions about the code
# ---------------------------------------------------------------------------

# Test for a break of this loop (not of one inside it)
static func has_break(body: Array) -> bool:
	for node in body:
		if node.n == "break":
			return true
		if node.n in ["block", "if", "stop", "mirrored"] and (has_break(node.body) or has_break(node.get("other", []))):
			return true
	return false

# Test for a condition that's always true (none at all, true, 1)
func is_always_true(test: Dictionary) -> bool:
	if test.is_empty():
		return true
	if test.n == "name" and test.path == "true":
		return true
	return test.n == "number" and test.v != 0.0

# Test for code that can wait or leave: a loop without either never ends
func can_wait(body: Array, seen: Dictionary, in_loop: bool) -> bool:
	for node in body:
		for id in method_calls(node):
			if not seen.has(id) and id.contains("."):
				seen[id] = true
				if calls_wait(called_body(id), seen):
					return true
		match node.n:
			"return":
				return true
			"break":
				if in_loop:
					return true
			"block", "stop", "mirrored":
				if can_wait(node.body, seen, in_loop):
					return true
			"if":
				if can_wait(node.body, seen, in_loop) or can_wait(node.other, seen, in_loop):
					return true
			"switch":
				if node.cases.any(func(c): return can_wait(c.body, seen, false)):
					return true
			"while", "for", "forever", "repeat", "options", "each":
				if node.has("every") or can_wait(node.body, seen, false):
					return true
			"call":
				if (node.path == "say" or node.path.ends_with(".say")) and classes[unit.cls].kind == "Dialogue":
					return true
				if node.path.begins_with("wait") or node.path.ends_with(".ask") or node.path in ["disappear", "end_attack", "ask", "restart_from", "go_to"]:
					return true
				if node.path in MOVES_WITH_WAIT + TURNS_WITH_WAIT and node.args.any(func(a): return a.name == "wait"):
					return true
				if StgLibrary.FORMATIONS.has(node.path) and node.args.any(func(a): return a.name == "every"):
					return true
				if node.path == "run" and pattern_waits(call_writer.only_argument(node).get("path", ""), seen):
					return true
				if node.path.ends_with(".fire_along") and node.args.any(func(a): return a.name == "every"):
					return true
				var found := call_writer.called_method(node.path)
				var id := "" if found.is_empty() else "%s.%s" % [found[0], node.path]
				if not found.is_empty() and not seen.has(id):
					seen[id] = true
					if calls_wait(found[1].body, seen):
						return true
	return false

# Test for a pattern that waits
func pattern_waits(cls: String, seen: Dictionary) -> bool:
	if not classes.has(cls) or not call_writer.is_pattern(cls) or seen.has(cls + ".main"):
		return false
	seen[cls + ".main"] = true
	var main := find_method(cls, "main")
	var here := unit
	unit = { "cls": cls }   # its methods are its class's
	var waits: bool = not main.is_empty() and calls_wait(main[1].body, seen)
	unit = here
	return waits

# The methods called by the expressions of a statement (not of the blocks in
# it), as "Class.method"
func method_calls(node: Dictionary) -> Array:
	var list := []
	for key in ["value", "test", "count", "args", "index", "a", "b", "first", "step", "over", "every"]:
		var part: Variant = node.get(key)
		for item in (part if part is Array else [part]):
			if not item is Dictionary:
				continue
			if item.get("n") == "call":
				var found := call_writer.called_method(item.path)
				if not found.is_empty():
					list.append("%s.%s" % [found[0], found[1].name])
			list.append_array(method_calls(item))
	return list

# The code of a method from its "Class.method"
func called_body(id: String) -> Array:
	return method_of(id.get_slice(".", 0), id.get_slice(".", 1)).body

# Same for a called method: its return only leaves the method
func calls_wait(body: Array, seen: Dictionary) -> bool:
	return can_wait(body.filter(func(n): return n.n != "return"), seen, false)

# ---------------------------------------------------------------------------
# Names and types
# ---------------------------------------------------------------------------

# A name declared in the script ({} if there's none)
func find_name(name: String) -> Dictionary:
	var s = scope
	while s != null:
		if s.names.has(name):
			return s.names[name]
		s = s.up
	return {}

# A built-in value that exists here: its rule (StgLibrary), [] if there's none
func value_rule(name: String) -> Array:
	if side != Side.ENEMY:
		return StgLibrary.PLAYER_VALUES.get(name, [])
	if in_event and unit.has("is_event") and name in ["this.angle", "this.speed", "this.value", "this.color", "this.length"]:
		return []   # a pattern's fields are where these were
	if in_event and (name == "this" or name.begins_with("this.")):
		return StgLibrary.BULLET_VALUES.get(name, [])
	return StgLibrary.VALUES.get(name, [])

# Every name that can be used here
func names_in_scope() -> Array:
	var list := []
	var s = scope
	while s != null:
		list.append_array(s.names.keys())
		s = s.up
	return list

# A variable of the method around an on_hp block
func other_routine_message(name: String) -> String:
	return "%s belongs to the method around this block, which runs later on its own: make it a field of the class" % name

# Test for a value that fits a type
func fits(type: String, v: Dictionary) -> bool:
	if type == "?" or v.t == "?" or v.t == type:
		return true
	if type == "Look" and v.t == "int":
		return true
	if type == "Curve" and v.t == "Bezier":
		return true
	if type in ["Text", "text"] and v.t in ["Text", "text"]:
		return true
	if type in StgLibrary.HANDLES and v.t == "null":
		return true
	if type == "bool":
		return v.t == "int"
	if is_enemy(type):
		if v.t == "null" or (type == "Entity" and is_enemy(v.t)) or (type == "Enemy" and v.t.begins_with("Enemy")):
			return true
		return type.contains(":") and v.t.contains(":") and type.get_slice(":", 1) in kinds_of(v.t.get_slice(":", 1))   # a class that extends it, or has it
	return v.get("zero", false) and type in StgLibrary.VALUE_TYPES

# What a type looks like, for error messages
static func wanted_text(type: String) -> String:
	if StgLibrary.NAMES.has(type):
		if names_of(type).is_empty():   # Music, before there's one
			return "a %s (there's none yet: add yours in assets/assets.json)" % type
		return "a %s, like %s.%s" % [type, type, names_of(type)[0]]
	if type.contains(":"):
		return "a %s" % type.get_slice(":", 1)
	if type in ["text", "Text"]:
		return "a text in quotes"
	return StgLibrary.UNIT_HINTS.get(type, "a %s" % type)

# Checks a value's type
func need(type: String, v: Dictionary, line: int, what: String) -> void:
	if fits(type, v):
		return
	var got: String = "a plain number (%s)" % v.x if v.t == "int" else wanted_text(v.t).get_slice(",", 0)
	err(line, "%s needs %s, not %s" % [what, wanted_text(type), got])

# The constants of a prefix
static func names_of(prefix: String) -> Array:
	var rule: Array = StgLibrary.NAMES[prefix]
	var list := []
	for name in rule[0]:
		var renamed = rule[1].find_key(name)
		list.append(name if renamed == null else renamed)
	return list
