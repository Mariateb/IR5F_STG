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
#   this file    checks names and types, writes the instructions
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
const SPECIAL := ["spawn", "summon", "run", "start", "print", "wait_until", "wait_for_move", "spawn_row", "spawn_ring", "summon_row", "summon_ring", "stop_other_tasks", "end_attack", "send", "wait_for_message", "wait_for_beat", "section", "load_map", "restart_from", "go_to", "keep_value"]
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
var ecl_lines := PackedInt32Array()  # the .ir5f line of each line of it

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
var hooks := []        # on_hp blocks left to write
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

# ---------------------------------------------------------------------------
# Output and errors
# ---------------------------------------------------------------------------

# The result as text
func ecl_text() -> String:
	return "\n".join(out)

# Writes instructions (one or more lines)
func emit(text: String, line: int) -> void:
	for l in text.split("\n"):
		out.append(l if l.ends_with(":") else "\t" + l)
		ecl_lines.append(line % LINES_PER_FILE)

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

# A message with its file and line, its names as the script writes them
func located(line: int, message: String) -> String:
	message = team_path.sub(message, "This.bosses[$1]", true)
	message = StgVisibility.plain_name(this_path.sub(message, "This", true))
	@warning_ignore("integer_division")
	var text := "%s:%d: %s" % [files[line / LINES_PER_FILE], line % LINES_PER_FILE, message]
	for pack in packs.values():
		text = text.replace(pack.prefix + "__", pack.prefix + ".")
	return text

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
			check_fought_alone(first, classes[first].line)
			entry_label(preview_class(first) if is_pattern(first) else first, [], true)
		for cls in classes.keys():
			check_class(cls)
		write_queue()
		for cls in classes.keys():   # the patterns nothing runs, for their mistakes
			if is_pattern(cls) and not is_abstract(cls) and not is_from_pack(cls) and not units.keys().any(func(u): return u.begins_with(cls + " ")) \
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
		for number in texts:
			emit("TXT %d | \"%s\"" % [number, texts[number]], 0)
	return finish()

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
	var values := bind(rule[0], node.args, node.line, node.path)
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
func preview_class(pattern: String) -> String:
	var name := pattern + "__preview"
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
			result = { "name": text_setting(shot, "name", shot), "shot": "", "bomb": "", "duration": 0, "invincibility": 0 }
			write_player_script(shot)
			result.shot = ecl_text()
			var given := get_setting(shot, "bomb")
			var bomb: String = given.value.get("path", "") if not given.is_empty() else ""
			if not given.is_empty() and (not classes.has(bomb) or classes[bomb].kind != "Bomb"):
				err(given.line, "bomb needs a class that extends Bomb")
			elif bomb != "":
				side = Side.BOMB
				out.clear()
				ecl_lines.clear()
				write_player_script(bomb)
				result.bomb = ecl_text()
				for name in ["duration", "invincibility"]:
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
	return reader.classes.keys().filter(func(c): return c.begins_with(start) and reader.classes[c].kind in kinds and not reader.is_abstract(c) and not reader.needs_team(c) \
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
		if classes[cls].line >= LINES_PER_FILE or not classes[cls].kind in kinds or is_abstract(cls) or needs_team(cls):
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
			note_changed_list(tokens, i)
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
			or name in StgLibrary.VALUE_TYPES + ["Point", "Player", "Field", "Background", "Screen", "Panel", "Camera", "Rules", "Sprite", "Option", "Task", "Laser", "Text", "Object"]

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
	var given := bind_nodes(StgLibrary.BULLET_SETTINGS, value.args, node.line, parent)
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
			err(classes[at].line, "say which type of attack it is too: class %s : SpellCard, TeamCard (or NonSpell, TimeoutCard, LastWord)" % at)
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
		var v := eval(given.value)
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
				if is_constant(f) and not is_changing_list(f):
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
		list.append_array(classes[c].fields.filter(is_changing_list))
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
	if is_built_in(StgVisibility.plain_name(m.name)):
		err(m.line, "%s() is already a built-in function: pick another name" % m.name)
	if m.params.size() > MAX_PARAMS:
		err(m.line, "%s has %d parameters: a method takes %d at most" % [m.name, m.params.size(), MAX_PARAMS])
	for p in m.params:
		p.type = var_type(p.type, m.line)
	if not m.type in ["void", "Point"]:
		m.type = var_type(m.type, m.line)

# Test for a built-in function
static func is_built_in(name: String) -> bool:
	return StgLibrary.FUNCTIONS.has(name) or StgLibrary.BOMB_FUNCTIONS.has(name) or StgLibrary.MATH.has(name) \
			or name in SPECIAL or name in SPECIAL_MATH or StgLibrary.HOOKS.has(name) or name in StgLibrary.TALK or name == "circle"

# Compiles a class even if nothing uses it, so its mistakes show (not one that
# others extend, or that's abstract: it may leave things for them to set)
func check_class(cls: String) -> void:
	var kind: String = classes[cls].kind
	if is_from_pack(cls) or is_abstract(cls) or classes.values().any(func(c): return c.parent == cls):
		return
	if kind == "Bullet":
		bullet_ecl(cls, {}, classes[cls].line)
	elif kind == "Curve":
		curve_label(cls, [])
	elif kind in StgLibrary.ATTACKS:   # written with its boss, if it has one
		for other in classes.keys():
			var bars: Dictionary = classes[other].settings.get("bars", {})
			if str(bars.get("value", "")).contains("\"%s\"" % cls):
				return
		if is_team_card(cls):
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
	var v := eval(node.value)
	if node.type in OBJECT_TYPES:
		need(node.type, v, node.line, node.name)
		if v.t == "Bezier":
			curve_ecl(v, false, node.line)
	else:
		var type: String = "Point" if node.type == "Point" else var_type(node.type, node.line)
		if type == "Text":
			v = as_text_number(v)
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
	elif type in ["Task", "Laser"]:
		err(node.line, "a list holds values that never change: a %s can't go in it%s" % [type, " (for several lasers, fire them into a Group)" if type == "Laser" else ""])
	elif node.value.items.size() > MAX_LIST:
		err(node.line, "a list holds %d values at most" % MAX_LIST)
	else:
		for item in node.value.items:
			var v := eval_as(type, item)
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
		if type in ["Task", "Laser", "Text"]:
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
		var entry := make_array(f, first_slot < FIRST_LOCAL, true)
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
			u.has_clock = unit.get("has_clock", classes[unit.cls].kind != "LastWord")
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
			err(line - line % LINES_PER_FILE + ecl_lines[i], "a curve only computes its points: it can't wait, fire or change anything")
		elif of_the_game.search(text) != null:
			err(line - line % LINES_PER_FILE + ecl_lines[i], "a curve only knows t and its settings: give it the rest when it's used, like Rose(size=this.hp * 1px)")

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
	return ecl_call(["CAK", unit.kept, label] if unit.kept > 0 else ["CAL", label], args)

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
	emit(ecl_call(["CAL", label], range(params).map(func(i): return "$%d" % (FIRST_LOCAL + i))), line)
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
	var changes := RegEx.create_from_string("^\\$([12]?\\d|3[01]) |\\brand\\(|\\$RANG\\b")
	for i in range(first_line, out.size()):
		var text: String = out[i].strip_edges()
		if text.ends_with(":"):
			continue
		if not text.begins_with("$") and not text.get_slice(" ", 0) in ["JMP", "RET", "REP", "END", "DRL", "DRC", "DRB", "DRS", "DRT"]:
			err(line - line % LINES_PER_FILE + ecl_lines[i], "on_draw only draws (%s): it can't wait, act or call other methods" % ", ".join(StgLibrary.DRAWING))
		elif changes.search(text) != null:
			err(line - line % LINES_PER_FILE + ecl_lines[i], "on_draw can't change the game: no fields, no random numbers")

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
	if hook.stops_rest:
		write_clock(hook.line)   # an attack's: it was stopped with the rest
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
			emit("ELK %s %s" % [values.get("look", "0"), values.get("radius", "-1")], line)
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
			write_team_wait(line)
			emit("JMP %s__bar1" % u.prefix, line)
			if not u.done.has("bars"):
				u.done["bars"] = true
				queue.append(write_bars.bind(cls))
			return
		"BossTeam":
			write_team(u, line)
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
			var v := eval_as(f.type, changed.value if not changed.is_empty() else f.value)
			need(f.type, v, changed.line if not changed.is_empty() else f.line, f.name)
			values[f.name] = v.x
		emit("$%d = %s" % [f.slot, values[f.name]], f.line)
		free_temps(0)
	for list in u.lists:
		fill_array(list[0], list[1])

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
	for k in ECLParser.PlayerEvents.size():
		if not find_method(u.cls, StgLibrary.COMMON_METHODS[k]).is_empty():
			emit("EPL %s %s" % [ECLParser.PlayerEvents.keys()[k], thread_label(u, StgLibrary.COMMON_METHODS[k])], line)

# on_player_move: every frame
func write_move_loop(label: String, line: int) -> void:
	emit("%s__loop:\nCAL %s\nPAU 1\nJMP %s__loop" % [label, label, label], line)

# Calls one of the methods the engine knows, if the class has it
func write_engine_call(u: Dictionary, name: String, line: int) -> void:
	var found := find_method(u.cls, name)
	if not found.is_empty():
		emit(method_call(method_label(u, found[0], name, u.get("is_event", false)), []), line)

# ---------------------------------------------------------------------------
# Bosses: one attack after the other
# ---------------------------------------------------------------------------

# The attacks of a boss: a list of bars, each a list of classes
func read_bars(cls: String) -> Array:
	var given := get_setting(cls, "bars")
	if given.is_empty() or given.value.get("n") != "list" or given.value.items.is_empty():
		err(classes[cls].line, "a boss needs its attacks: bars = [[Opening, FirstCard], [LastCard]];")
		return []
	var bars := []
	for item in given.value.items:
		var bar := []
		for a in (item.items if item.get("n") == "list" else [item]):
			var name: String = a.get("path", "")
			if a.get("n") != "name" or not classes.has(name) or not classes[name].kind in StgLibrary.ATTACKS:
				err(a.get("line", given.line), "bars needs attacks (classes that extend NonSpell, SpellCard, TimeoutCard or LastWord)%s" % did_you_mean(name, classes.keys()))
				continue
			bar.append(name)
		var shared := bar.filter(is_team_card)
		if not shared.is_empty() and bar.size() > 1:
			err(item.get("line", given.line), "%s needs a health bar to itself: [%s]" % [shared[0], shared[0]])
		if bar.size() > StgLibrary.MAX_BAR_ATTACKS:
			err(item.line, "a bar holds %d attacks at most" % StgLibrary.MAX_BAR_ATTACKS)
		elif not bar.is_empty():
			bars.append(bar)
	return bars

# The attacks of a boss, without what's wrong with them (read_bars says it)
func read_attacks(cls: String) -> Array:
	var list := []
	var given: Dictionary = get_setting(cls, "bars").get("value", {})
	for item in given.get("items", []):
		for a in (item.items if item.get("n") == "list" else [item]):
			if classes.has(a.get("path", "")):
				list.append(a.path)
	return list

# Writes every attack of a boss: a bar's HP is its attacks' together. An
# attack starts when the HP falls to its part (ETH), or when the last bar is
# empty (EDT). When an attack's time runs out, the HP falls to its end (__clock)
func write_bars(cls: String) -> void:
	var boss := unit_of(cls)
	var bars := read_bars(cls)
	var line: int = classes[cls].line
	if bars.is_empty():
		emit(cls + "__bar1:\nTEN", line)
		return
	if needs_team(cls) and teams_with([cls]).is_empty():
		err(line, "%s has a TeamCard, so it needs a team: class Name : BossTeam { bosses = [%s, ...]; }" % [cls, cls])
	var previous := {}
	for b in bars.size():
		var tops := ["0"]      # the HP when each attack starts, then 0
		for i in range(bars[b].size() - 1, -1, -1):
			tops.push_front(join("+", tops[0], attack_hp(bars[b][i])))
		for i in bars[b].size():
			line = classes[bars[b][i]].line
			var u := make_unit(bars[b][i], "%s__%d_%d" % [cls, b + 1, i + 1], boss.slots)
			u.boss = cls
			u.bottom = tops[i + 1]
			for f in boss.fields:   # the boss's own fields: boss.name
				u.scope.names["boss." + f.name] = boss.scope.names[f.name]
			emit("%s__%d_%d:" % [cls, b + 1, i + 1] if i > 0 else "%s__bar%d:" % [cls, b + 1], line)
			if not previous.is_empty():
				write_attack_end(previous)
				write_team_wait(line)
				emit("PAU %d" % (StgLibrary.REST_SAME_BAR if i > 0 else StgLibrary.REST_NEXT_BAR), line)
			if i == 0:
				emit("ECR %d\nEHP %s" % [bars.size() - 1 - b, tops[0]], line)
				for k in range(1, bars[b].size()):
					emit("ETH %s %s__%d_%d" % [tops[k], cls, b + 1, k + 1], line)
				emit("EDT %s__bar%d" % [cls, b + 2], line)   # the next bar, or the end
			previous = u
			if is_team_card(u.cls):
				write_shared_part(u, cls)
				continue
			write_attack_start(u, cls, tops[i], i > 0)
			for name in method_names(u.cls):   # even the ones nothing calls, for their mistakes
				method_label(u, find_method(u.cls, name)[0], name)
	line = classes[cls].line
	emit("%s__bar%d:" % [cls, bars.size() + 1], line)
	write_attack_end(previous, true)
	emit("SFX DEFEATED", line)
	write_engine_call(boss, "on_defeat", line)
	emit("PAU %d\nTEN" % StgLibrary.REST_NEXT_BAR, line)

# An attack's part of the bar
func attack_hp(cls: String) -> String:
	if classes[cls].kind == "TimeoutCard":
		return str(StgLibrary.TIMEOUT_HP)
	return setting_value(cls, "hp").x

# Writes the start of an attack: the card, the boss goes to its place, then main
func write_attack_start(u: Dictionary, boss: String, top: String, set_hp: bool) -> void:
	var cls: String = u.cls
	var kind: String = classes[cls].kind
	var line: int = classes[cls].line
	begin_routine(u, cls, u.scope, "TEN")
	write_card(cls)
	var at := setting_value(boss if get_setting(cls, "position").is_empty() else cls, "position")
	if read_attacks(boss).any(sets_movement):
		write_movement([cls, boss], {}, line, true)
	emit("MOV %s %s %d OUT_SINE\nPAU %d" % [at.x, at.y, StgLibrary.ATTACK_INTRO, StgLibrary.ATTACK_INTRO], line)
	if set_hp:
		emit("EHS %s" % top, line)   # shots during the pause don't count
	write_attack_code(u, line)

# What an attack does once its boss is there
func write_attack_code(u: Dictionary, line: int) -> void:
	write_clock(line)
	write_fields(u)
	write_player_reactions(u, line)
	write_engine_call(u, "main", line)
	emit("TEN", line)

# Declares an attack: its card, its timer, and what it drops
func write_card(cls: String) -> void:
	var kind: String = classes[cls].kind
	var line: int = classes[cls].line
	if kind == "NonSpell":
		emit("TMR %s" % setting_value(cls, "time").x, line)
	else:
		var name := text_setting(cls, "name")
		if name == "":
			err(line, "%s needs a name: name = 'Sign \"Name\"';" % cls)
		emit("CRD %s %s" % ["0" if kind == "LastWord" else setting_value(cls, "time").x, name], line)
		if kind == "TimeoutCard":
			emit("CTY TIMEOUT", line)
		elif kind == "LastWord":
			emit("CTY LAST_WORD", line)
		var goal := text_setting(cls, "goal")
		if goal != "":
			emit("CGO " + goal, line)
		emit("SFX SPELL_CARD", line)
	emit("EIT %s %s %s" % [setting_value(cls, "power_items").x, setting_value(cls, "point_items").x, setting_value(cls, "life_pieces").x], line)

# ---------------------------------------------------------------------------
# An attack for a whole team: class Eclipse : SpellCard, TeamCard
# ---------------------------------------------------------------------------

# Test for an attack that all the bosses of a team do together
func is_team_card(cls: String) -> bool:
	return parents(cls).any(func(c): return StgLibrary.TEAM_CARD in classes[c].get("interfaces", []))

# Test for a boss or an attack that only works in a team
func needs_team(cls: String) -> bool:
	return is_team_card(cls) or (classes[cls].kind == "Boss" and read_attacks(cls).any(is_team_card))

func check_fought_alone(cls: String, line: int) -> void:
	if is_team_card(cls):
		err(line, "%s is a TeamCard: play the team of the bosses who have it" % cls)
	elif needs_team(cls):
		err(line, "%s has a TeamCard (%s), so it can't be fought alone: spawn its team" % [cls, read_attacks(cls).filter(is_team_card)[0]])

# The bosses of a team, without what's wrong with them (read_bosses says it)
func team_list(team: String) -> Array:
	var given: Dictionary = get_setting(team, "bosses").get("value", {})
	return given.get("items", []).map(func(i): return i.get("path", "")).filter(func(b): return classes.has(b) and classes[b].kind == "Boss")

# The teams that one of these is, or is in: a team, a boss, or the attack of one
func teams_with(list: Array) -> Array:
	return classes.keys().filter(func(team): return classes[team].kind == "BossTeam" and not is_abstract(team) \
			and (team in list or team_list(team).any(func(b): return b in list or read_attacks(b).any(func(a): return a in list))))

# A team's bosses have their TeamCards at the same places: they go from one
# attack to the next together
func check_team_cards(team: String, line: int) -> void:
	var bosses := team_list(team)
	var attacks := bosses.map(read_attacks)
	for b in bosses.size():
		for k in attacks[b].size():
			var card: String = attacks[b][k]
			if not is_team_card(card):
				continue
			for other in bosses.size():
				if not card in attacks[other]:
					err(line, "%s has %s, but %s doesn't: every boss of the team needs it in its bars" % [bosses[b], card, bosses[other]])
				elif k >= attacks[other].size() or attacks[other][k] != card:
					err(line, "%s is attack number %d of %s, and number %d of %s: it has to be at the same place" % [card, k + 1, bosses[b], attacks[other].find(card) + 1, bosses[other]])

# What each boss does for it: go to its place. Another enemy runs the attack
func write_shared_part(u: Dictionary, boss: String) -> void:
	var line: int = classes[u.cls].line
	u.is_shared = true
	begin_routine(u, u.cls, u.scope, "TEN")
	if not get_setting(u.cls, "position").is_empty():
		err(get_setting(u.cls, "position").line, "a TeamCard has no position: each boss goes to its own")
	emit("EIT 0 0 0", line)
	emit("ETA " + shared_label(u.cls), line)
	if read_attacks(boss).any(sets_movement):
		write_movement([u.cls, boss], {}, line, true)
	var at := setting_value(boss, "position")
	emit("MOV %s %s %d OUT_SINE\nTEN" % [at.x, at.y, StgLibrary.ATTACK_INTRO], line)

# The label where the enemy who runs it starts
func shared_label(cls: String) -> String:
	var label := cls + "__shared"
	if not entries.has(label):
		entries[label] = label
		queue.append(write_shared_attack.bind(label, cls))
	return label

# Writes a TeamCard, once for all the bosses
func write_shared_attack(label: String, cls: String) -> void:
	var line: int = classes[cls].line
	var u := make_unit(cls, label)
	u.is_shared = true
	u.bottom = "0"
	begin_routine(u, cls, u.scope, "TEN")
	emit("%s:\nEHP %s\nEDT %s__end" % [label, attack_hp(cls), label], line)
	write_card(cls)
	emit("PAU %d" % StgLibrary.ATTACK_INTRO, line)
	write_attack_code(u, line)
	emit("%s__end:\nCEN" % label, line)
	begin_routine(u, cls, u.scope, "TEN")
	write_engine_call(u, "on_end", line)
	emit("TEN", line)
	for name in method_names(cls):
		method_label(u, find_method(cls, name)[0], name)

# This.bosses[1], written bosses__1: a boss of the team, of its own class
func team_boss(name: String, line: int) -> Dictionary:
	var number := name.trim_prefix(StgLibrary.TEAM_BOSS).to_int()
	var cls: String = unit.get("cls", "")
	var own: String = unit.get("boss", cls)
	var teams := teams_with([own])
	if teams.is_empty():
		teams = teams_with([cls])   # one of its attacks, played alone
	if teams.is_empty():
		return bad(line, "This.bosses is for a BossTeam, its bosses and their attacks%s" % (": %s is in no team" % own if classes.has(own) and classes[own].kind == "Boss" else ""))
	var found := ""
	for team in teams:
		var bosses := team_list(team)
		if number >= bosses.size():
			return bad(line, "%s has %d bosses: This.bosses[0] to This.bosses[%d]" % [team, bosses.size(), bosses.size() - 1])
		if found != "" and found != bosses[number]:
			return bad(line, "This.bosses[%d] is a %s in one team and a %s in %s: it has to be the same class" % [number, found, bosses[number], team])
		found = bosses[number]
	var is_own: bool = team_list(teams[0]).find(own) == number   # fought alone, it's the only one there
	return { "t": enemy_type(found), "x": "team_boss(%d, %d)" % [number, int(is_own)], "c": false }

# Starts the thread that ends the attack when its time is over
func write_clock(line: int) -> void:
	if unit.has("bottom") and unit.get("has_clock", classes[unit.cls].kind != "LastWord"):
		uses_clock = true
		emit("TGO __clock %s" % unit.bottom, line)

# Whether the script has a team of bosses: any Boss can be fought in it, or alone
func has_team() -> bool:
	return classes.values().any(func(c): return c.kind == "BossTeam")

# A boss of a team waits for the others before its next attack
func write_team_wait(line: int) -> void:
	if has_team():
		var wait := new_label("team_wait")
		var go := new_label("team_go")
		emit("ETW\n%s:\nJMP %s ($WAITING == 0)\nPAU 1\nJMP %s\n%s:" % [wait, go, wait, go], line)

# The bosses of a team
func read_bosses(cls: String) -> Array:
	var given := get_setting(cls, "bosses")
	var least: int = StgLibrary.TEAM_BOSSES[0]
	var most: int = StgLibrary.TEAM_BOSSES[1]
	if given.is_empty() or given.value.get("n") != "list":
		err(classes[cls].line, "a team needs its bosses: bosses = [Moon, Sun];")
		return []
	var bosses := []
	for item in given.value.items:
		var name: String = item.get("path", "")
		if item.get("n") != "name" or not classes.has(name) or classes[name].kind != "Boss":
			err(item.get("line", given.line), "bosses needs classes that extend Boss%s" % did_you_mean(name, classes.keys()))
		elif is_abstract(name):
			err(item.get("line", given.line), "%s is abstract: only a class that extends it can fight" % name)
		else:
			bosses.append(name)
	if given.value.items.size() < least or given.value.items.size() > most:
		err(given.line, "a team has %d or %d bosses" % [least, most])
	return bosses

# Writes a team: an enemy nobody sees brings the bosses, and stays until
# they're all gone. They fight by themselves (write_bars)
func write_team(u: Dictionary, line: int) -> void:
	emit("ETB %s" % setting_value(u.cls, "next_attack").x, line)
	for boss in read_bosses(u.cls):
		emit("EBS %s %s -8192 1000\nETJ $NEW" % [entry_label(boss, []), setting_value(boss, "position").x], line)
	check_team_cards(u.cls, get_setting(u.cls, "bosses").get("line", line))
	write_engine_call(u, "on_start", line)
	var wait := new_label("team_fight")
	emit("ETS\n%s:\nPAU 1\nJMP %s ($TEAM > 0)" % [wait, wait], line)
	write_engine_call(u, "on_defeat", line)
	emit("EDL", line)

# Writes the end of an attack (a card's bullets: cleared by PlayerRules). In a
# team, what's left on the field stays until they're all down (step_team)
func write_attack_end(u: Dictionary, is_last := false) -> void:
	var line: int = classes[u.cls].line
	begin_routine(u, u.cls, u.scope, "TEN")
	if u.has("is_shared"):   # the one who ran it ends the card, and runs on_end
		var wait := new_label("shared_end")
		var go := new_label("shared_over")
		emit("ETD %d\n%s:\nJMP %s ($SHARED == 0)\nPAU 1\nJMP %s\n%s:" % [int(is_last), wait, go, wait, go], line)
		return
	emit("CEN", line)
	var in_team := new_label("in_team") if has_team() else ""
	if in_team != "":
		emit("ETD %d\nJMP %s ($INTEAM)" % [int(is_last), in_team], line)
	if classes[u.cls].kind == "NonSpell":
		emit("XCL -1 NORMAL", line)
	if uses_areas:
		emit("XAR", line)
	if uses_walls:
		emit("TWX", line)
	if uses_player_effects:
		emit("PCL", line)
	if in_team != "":
		emit(in_team + ":", line)
	write_engine_call(u, "on_end", line)

# ---------------------------------------------------------------------------
# Shot types and bombs
# ---------------------------------------------------------------------------

# Writes a ShotType or a Bomb. A bomb's on_end goes after its main, at
# PlayerScript.END_LABEL: the engine runs it when the bomb is over
func write_player_script(cls: String) -> void:
	var line: int = classes[cls].line
	var u := make_unit(cls, cls)
	begin_routine(u, cls, u.scope, "JMP __finish")
	free_slots = range(u.slots, PlayerScript.LOCAL_VARS)
	write_fields(u)
	for name in ["main", "on_end"]:
		var found := find_method(cls, name)
		if found.is_empty():
			if name == "main":
				err(line, "%s needs a void main() { }" % cls)
			continue
		if name == "on_end":
			emit("JMP __finish\n%s:" % PlayerScript.END_LABEL, line)
			style_now = ""
			at_bomb_end = true
		owner = found[0]
		write_block(found[1].body)
	emit("__finish:", line)

# Copies a method where it's called (player scripts have no calls).
# results: the variables for the value it gives back
func write_inline(found: Array, name: String, node: Dictionary, results := []) -> void:
	var id := "%s.%s" % [found[0], name]
	if id in inlined:
		err(node.line, "%s calls itself: a shot or a bomb can't do that" % name)
		return
	var values := method_args(name, found, node.args, node.line)
	var done := new_label("return")
	var before := [scope, owner, ending, loops, returns, result_slots]
	scope = { "names": {}, "up": unit.scope if found[0] != "" else unit.function_scope }
	owner = found[0]
	ending = "JMP " + done
	loops = []
	returns = "" if found[1].type == "void" else found[1].type
	result_slots = results
	check_returns(name, found[1])
	inlined.append(id)
	for i in found[1].params.size():
		var p: Dictionary = found[1].params[i]
		emit("$%d = %s" % [declare_local(p.name, p.type, node.line), values[i]], node.line)
	write_block(found[1].body)
	emit(done + ":", node.line)
	close_scope()
	inlined.pop_back()
	scope = before[0]
	owner = before[1]
	ending = before[2]
	loops = before[3]
	returns = before[4]
	result_slots = before[5]
	style_now = ""

# YinYangOrb.fire(angle, speed=, at=Player + (0px, -16px)): the shot's
# settings first, if they aren't already set, then the shot
func write_player_shot(cls: String, node: Dictionary) -> void:
	var line: int = node.line
	var split := split_settings(node, StgLibrary.PLAYER_FIRE, StgLibrary.SHOT_SETTINGS)
	var values := bind(StgLibrary.PLAYER_FIRE, split.args, line, node.path)
	var settings := class_settings(cls, split.settings, line)
	if settings.values.sprite == "":
		err(line, "%s needs a sprite: sprite = Sprite.NEEDLE;" % cls)
	settings.values.walls = str(ECLParser.Walls.get(settings.values.walls, settings.values.walls))   # LEFT is an angle in a player script
	var setup := PackedStringArray()
	for rule in StgLibrary.SHOT_TOOLS:
		var name: String = rule[0][0]
		if side == Side.SHOT and name in StgLibrary.BOMB_SETTINGS:
			if settings.given.has(name):
				err(line, "%s is for the shots of a bomb" % name)
			continue
		if rule[0].any(func(n): return setting_names.has(n)):
			setup.append(rule[1].format(settings.values))
	var at := { "t": "place", "base": "", "x": "0", "y": "0" }
	if not split.at.is_empty():
		at = eval(split.at)
		need("place", at, line, "at")
		if at.t != "place":
			return
	var text := "\n".join(setup)
	if text != "" and (text != style_now or not settings.c):
		emit(text, line)
	style_now = text if settings.c else ""
	var s: Dictionary = settings.values
	emit(ecl_call(["SHT"] if at.base == "" else ["SHO", at.base], [s.sprite, at.x, at.y, values.angle, values.speed, s.damage, s.hitbox]), line)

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
			split.settings[fields[a.name].name if fields.has(a.name) else a.name] = { "value": a.value, "line": node.line, "scope": scope }
		else:
			err(node.line, "%s has no %s=%s" % [node.path, a.name, did_you_mean(a.name, own + changed + ["at"])])
	return split

# The settings of a class as ECL, some of them changed: { values, given, c }.
# given: the ones that aren't the default. fields: a bullet's (bullet_fields)
func class_settings(cls: String, changed: Dictionary, line: int, fields := {}) -> Dictionary:
	var values := {}
	var given := {}
	var constant := true
	var here := scope
	for p in StgLibrary.signature(StgLibrary.CLASSES[classes[cls].kind]):
		values[p.name] = p.default
		var found: Dictionary = changed.get(p.name, get_setting(cls, p.name))
		if found.is_empty():
			continue
		if p.type == "Bullet":   # trail = Spark
			values[p.name] = trail_label(cls, found.value, line if found.has("scope") else found.line)
			if values[p.name] != "":
				given[p.name] = true
			continue
		scope = found.scope if found.has("scope") else { "names": fields, "up": class_scope(found.cls) }
		var v := eval(found.value)
		scope = here
		need(p.type, v, line if found.has("scope") else found.line, p.name)
		values[p.name] = v.x
		given[p.name] = true
		constant = constant and v.c
	return { "values": values, "given": given, "c": constant }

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
		"set_item": write_set_item(node)
		"next_enemy":   # for ... in find_all()
			var one := eval_name(node)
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
		"call": write_call(node)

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
		var v := eval_as(returns, node.value)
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
	if is_changing_list(node):
		if scope.names.has(node.name):
			err(node.line, "%s is already declared" % node.name)
		var list := make_array(node, false)
		fill_array(list, node)
		scope.names[node.name] = list
		return
	if node.type in OBJECT_TYPES or node.list:
		declare_constant(node)
		return
	if node.type == "Point":
		write_point_variable(node)
		return
	var type := var_type(node.type, node.line)
	var v := eval_as(type, node.value)   # before the name exists: int a = a; is an error
	need(type, v, node.line, node.name)
	var slot := declare_local(node.name, type, node.line)
	emit("$%d = %s" % [slot, v.x], node.line)

# point name = value; two variables, name.x and name.y
func write_point_variable(node: Dictionary) -> void:
	var v := eval_as("Point", node.value)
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
		var v := assigned_value(node, eval_name(node))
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
		write_point(entry, assigned_value(node, eval_name(node)), node.line)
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
		v = eval_as(before.t, node.value)
	if node.op != "=":
		v = binary(node.op[0], before, v, node.line)
	need(before.t, v, node.line, node.path)
	return v

# left.anger = 3; the field of an enemy kept in a variable. False if it isn't one
func write_enemy_field(node: Dictionary) -> bool:
	var other := enemy_before_dot(node.path, node.line)
	if other.is_empty():
		return false
	var member: String = node.path.get_slice(".", node.path.get_slice_count(".") - 1)
	var field := enemy_field(other, member, node.line)
	if field.is_empty():
		if StgLibrary.ENEMY_VALUES.has(member) and hidden_member(other, member, node.line) == "":
			err(node.line, "%s can only be read%s" % [node.path, ": use %s(...)" % node.path.replace(".hp", ".set_hp") if member == "hp" else ""])
		else:
			no_enemy_member(other, member, node.line)
		return true
	var v := assigned_value(node, { "t": field.type, "x": "enemy_var(%s, %d)" % [other.x, field.slot], "c": false })
	emit("EOR %s\n$%d = %s" % [other.x, field.slot, v.x], node.line)
	return true

# if (test) body else other
func write_if(node: Dictionary) -> void:
	var test := condition(node.test)
	var other := new_label("else")
	var before := style_now
	emit("JMP %s %s" % [other, negate(test)], node.line)
	scope = { "names": known_kinds(node.test, node.body), "up": scope }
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
	var v := eval(node.value)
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
			var wanted := eval(value)
			var test := binary("==", v, wanted, c.line)
			if test.t == "?":
				continue
			if not wanted.c:
				err(c.line, "a case needs a fixed value: use if for the ones that change")
			elif seen.has(wanted.x):
				err(c.line, "this value already has a case")
			seen[wanted.x] = true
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
		var time := eval(node.every)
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
		var count := eval(node.count)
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
			emit("JMP %s %s" % [loop.out, negate(condition(node.test))], line)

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
	if node.has("every") and fits("Frames", eval(node.every)):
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
		var given := bind_nodes("int amount, Angle start_angle=0", over.args, line, "circle")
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
		var cls := searched_class(over)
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
	elif over.get("n") == "name" and find_list_entry(over.path).get("k") == "array":
		var list := find_list_entry(over.path)
		if not can_use(list, over.path, line):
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
	var values := bind("int player=1", node.args, node.line, "stop_time")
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
		if side != Side.ENEMY or in_event or kind == "LastWord" or not kind in StgLibrary.ATTACKS:
			err(node.line, "on_time_left is for the attacks of a boss that have a time")
			return
	elif side != Side.ENEMY or in_event or kind == "TimeoutCard" or not kind in ["Enemy", "Entity"] + StgLibrary.ATTACKS:
		err(node.line, "%s is for enemies and the attacks of a boss that can be shot%s" % [node.path, " (a pattern leaves that to what runs it)" if kind in StgLibrary.PATTERNS else ""])
		return
	elif args.size() == 1 and args[0].value.get("unit", "") == "%":   # on_hp(50%)
		var full: String = setting_value(unit.cls, "hp").x if unit.has("bottom") else "$MAXHP"
		args = [{ "name": "", "value": { "n": "ecl", "v": { "t": "int", "x": join("/", join("*", full, str(int(args[0].value.v))), "100"), "c": false } } }]
	var rule: Array = StgLibrary.HOOKS[node.path]
	var values := bind(rule[0], args, node.line, node.path)
	var label := new_label("hook")
	values["label"] = label
	if values.has("message"):
		values.message = message_number(values.message, node.line, awaited)
	if values.has("hp"):
		values["hp"] = join("+", unit.get("bottom", "0"), values.hp)   # in an attack: its own HP
	emit(rule[1].format(values), node.line)
	hooks.append({ "label": label, "body": node.body, "scope": scope, "line": node.line, "unit": unit, "owner": owner, "stops_rest": node.path != "on_message" })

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
				if node.path == "run" and pattern_waits(only_argument(node).get("path", ""), seen):
					return true
				if node.path.ends_with(".fire_along") and node.args.any(func(a): return a.name == "every"):
					return true
				var found := called_method(node.path)
				var id := "" if found.is_empty() else "%s.%s" % [found[0], node.path]
				if not found.is_empty() and not seen.has(id):
					seen[id] = true
					if calls_wait(found[1].body, seen):
						return true
	return false

# Test for a pattern that waits
func pattern_waits(cls: String, seen: Dictionary) -> bool:
	if not classes.has(cls) or not is_pattern(cls) or seen.has(cls + ".main"):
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
				var found := called_method(item.path)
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
# Calls
# ---------------------------------------------------------------------------

# The method a call means: attack(), this.attack() or super.attack().
# [the class it's in, the method], [] if there's none
func called_method(path: String) -> Array:
	if unit.is_empty():
		return []
	var name := path
	var cls: String = unit.cls
	if path.begins_with("this."):
		name = path.substr(5)
	elif path.begins_with("super."):
		if owner == "":   # outside the classes
			return []
		name = path.substr(6)
		cls = classes[owner].parent
	return [] if name.contains(".") else find_method(cls, name)

# Writes a call
func write_call(node: Dictionary) -> void:
	var name: String = node.path
	var line: int = node.line
	var found := called_method(name)
	var object := name.get_slice(".", 0)
	var other := enemy_before_dot(name, line)
	var task := task_before_dot(name)
	var laser := laser_before_dot(name)
	var talker := speaker_before_dot(name, line)
	var bullet := bullet_before_dot(name)
	if talker != "":
		write_talk(talker, node)
	elif not bullet.is_empty():
		write_bullet_order(bullet, node)
	elif not laser.is_empty():
		write_laser_order(laser, node)
	elif not task.is_empty():
		if name.ends_with(".stop"):
			bind("", node.args, line, name)
			emit("TKI " + task.x, line)
		else:
			err(line, "a Task can't %s(): it has stop() and is_running" % name.get_slice(".", name.get_slice_count(".") - 1))
	elif find_list_entry(name.left(maxi(name.rfind("."), 0))).get("k") in ["array", "list"]:
		write_list_call(node)
	elif is_group(name.left(maxi(name.rfind("."), 0))):
		write_group_call(name.left(name.rfind(".")), name.get_slice(".", name.get_slice_count(".") - 1), node)
	elif not other.is_empty():
		write_order(other, node)
	elif not found.is_empty():
		var method := name.get_slice(".", name.get_slice_count(".") - 1)
		if side != Side.ENEMY:
			write_inline(found, method, node)
		else:
			var args := method_args(name, found, node.args, line)
			emit(method_call(method_label(unit, found[0], method, in_event), args), line)
		style_now = ""   # it may have set another one
	elif name.begins_with("super.") and owner == "":
		err(line, "super is for the methods of a class")
	elif name.begins_with("super."):
		err(line, "%s extends %s, which has no %s()" % [owner, classes[owner].parent, name.substr(6)])
	elif name.contains(".") and classes.has(object):
		write_class_call(object, node)
	elif side != Side.ENEMY:
		write_player_call(node)
	elif name in SPECIAL:
		write_special(node)
	elif name in StgLibrary.DRAWING and method_now != StgLibrary.DRAW_HOOK:
		err(line, "%s goes in void on_draw() { }, which runs every frame" % name)
	elif name == "complete_goal" and classes[unit.cls].kind in StgLibrary.ATTACKS and text_setting(unit.cls, "goal").trim_prefix("\"").trim_suffix("\"") == "":
		err(line, "complete_goal() is for a card with a goal: goal = \"Graze 100 bullets\";")
	elif unit.has("is_shared") and name in StgLibrary.ENEMY_ORDERS and not name in StgLibrary.TEAM_CARD_ORDERS:
		err(line, "a TeamCard isn't on the field, its bosses are: This.bosses[0].%s(...)" % name)
	elif StgLibrary.FUNCTIONS.has(name):
		var rule: Array = StgLibrary.FUNCTIONS[name]
		var values := bind(rule[0], node.args, line, name)
		if name == "set_hp" and unit.has("bottom"):
			values.hp = join("+", unit.bottom, values.hp)   # in an attack: its own HP
		write_template(template_of(rule, values), values, node.args, rule[0], line)
		if values.get("wait", "0") != "0" and name in MOVES_WITH_WAIT:
			if not values.wait.is_valid_int():
				err(line, "wait is true or false")
			write_special({ "path": "wait_for_move", "args": [], "line": line })
		elif values.get("wait", "0") != "0" and name in TURNS_WITH_WAIT:
			if values.time == "0":
				err(line, "%s goes on forever without a time: give it one to wait for its end" % name)
			emit("PAU " + values.time, line)
	elif object == "Player" and name.trim_prefix("Player.") in StgLibrary.PLAYER_ORDERS:
		write_mover_order("-2", "$PX", name.trim_prefix("Player."), node)
	else:
		unknown_call(node, StgLibrary.FUNCTIONS.keys() + SPECIAL)

# Who a say(), show_portrait() or hide_portrait() is for (the WHO of DSY):
# boss.say(...), Player.say(...), say(...). "" for any other call
func speaker_before_dot(name: String, line: int) -> String:
	if not name.get_slice(".", name.get_slice_count(".") - 1) in StgLibrary.TALK or not called_method(name).is_empty():
		return ""
	var before := name.left(maxi(name.rfind("."), 0))
	if StgLibrary.SPEAKERS.has(before):
		return str(StgLibrary.SPEAKERS[before])
	return enemy_before_dot(name, line).get("x", "")

# boss.say("..."), Player.show_portrait(): speech bubbles and portraits
func write_talk(who: String, node: Dictionary) -> void:
	var line: int = node.line
	var what: String = node.path.get_slice(".", node.path.get_slice_count(".") - 1)
	if side != Side.ENEMY or in_event:
		err(line, "%s() is for enemies, bosses, attacks, stages and dialogues" % what)
		return
	if what == "ask":
		eval_question(who, node)
		return
	var kind: String = classes[unit.cls].kind
	if kind == "Stage" and who == str(DialogueState.SELF):
		err(line, "a stage isn't on the field: say who, like This.boss.%s(...) or Player.%s(...)" % [what, what])
		return
	var rule: Array = StgLibrary.TALK[what]
	var values := bind(rule[0], node.args, line, node.path)
	values["who"] = who
	if what == "say" and values.time == "0" and kind == "Dialogue":
		values.time = setting_value(unit.cls, "line_time").x
	if what == "say" and kind == "Dialogue" and not node.args.any(func(a): return a.name == "offset") and node.args.size() < 4:
		var moved := setting_value(unit.cls, "offset")
		values.offset = "%s %s" % [moved.x, moved.y]
	if values.has("text"):
		if values.text.length() > StgLibrary.MAX_SAY:
			err(line, "%d letters don't fit in a bubble: %d at most, say the rest in another one" % [values.text.length(), StgLibrary.MAX_SAY])
		elif values.text.contains("\n"):
			err(line, "the lines of a bubble are cut by the engine: write the text on one line")
			return
	emit(rule[1].format(values), line)
	if what == "say" and kind == "Dialogue":   # until it's passed
		var top := new_label("say")
		emit("%s:\nPAU 1\nJMP %s ($SAYING == 1)" % [top, top], line)

# boss.ask("Fight?", "Yes", "No"): the number of the answer, 0 for the first
func eval_question(who: String, node: Dictionary) -> Dictionary:
	var line: int = node.line
	if side != Side.ENEMY or not in_method() or classes[unit.cls].kind != "Dialogue":
		return bad(line, "ask() goes in a Dialogue, where the game waits for the answer")
	var said := []
	for a in node.args:
		var v := eval(a.value)
		if not v.t in ["text", "Text"] or a.name != "" or v.x.contains("\n"):
			return bad(line, "ask takes a question and its answers: This.boss.ask(\"Fight?\", \"Yes\", \"No\")")
		said.append(text_in_ecl(v, line))
	if said.size() < 3 or said.size() > StgLibrary.MAX_ANSWERS + 1:
		return bad(line, "a question has 2 to %d answers: This.boss.ask(\"Fight?\", \"Yes\", \"No\")" % StgLibrary.MAX_ANSWERS)
	if said[0].length() > StgLibrary.MAX_SAY:
		return bad(line, "%d letters don't fit in a bubble: %d at most" % [said[0].length(), StgLibrary.MAX_SAY])
	var moved := setting_value(unit.cls, "offset")
	emit("DSY %s 0 0 %s %s | \"%s\"" % [who, moved.x, moved.y, said[0]], line)
	for text in said.slice(1):
		emit("DCH | \"%s\"" % text, line)
	var top := new_label("ask")
	emit("%s:\nPAU 1\nJMP %s ($SAYING == 1)" % [top, top], line)
	var chosen := new_temp(line)
	emit("%s = $ANSWER" % chosen, line)
	return { "t": "int", "x": chosen, "c": false }

# beam.turn(45deg, over=60f): orders to one laser
func write_laser_order(laser: Dictionary, node: Dictionary) -> void:
	if not StgLibrary.LASER_METHODS.has(laser.member):
		err(node.line, "a Laser has no %s()%s (it has: %s)" % [laser.member, did_you_mean(laser.member, StgLibrary.LASER_METHODS.keys()), ", ".join(StgLibrary.LASER_METHODS.keys())])
		return
	var rule: Array = StgLibrary.LASER_METHODS[laser.member]
	var values := bind(rule[0], node.args, node.line, node.path)
	values["laser"] = laser.x
	emit(rule[1].format(values), node.line)

# left.move_to(...), left.start(attack(3)): another enemy does it
func write_order(other: Dictionary, node: Dictionary) -> void:
	var line: int = node.line
	var method: String = node.path.get_slice(".", node.path.get_slice_count(".") - 1)
	var cls: String = other.t.get_slice(":", 1) if other.t.contains(":") else ""
	if method == "start":
		var what := only_argument(node)
		var name: String = what.get("path", "")
		if cls == "":
			err(line, "to start a method of its class, say which class it is: Puppet left = summon(Puppet, ...);")
			return
		var member := visibility.find(cls, name, "methods", line) if classes.has(cls) else { "name": name }
		if member.get("hidden", "") != "":
			err(line, member.hidden)
			return
		var found := find_method(cls, member.name) if not member.is_empty() else []
		if found.is_empty():
			err(line, "start needs a method of %s%s" % [cls, did_you_mean(name, method_names(cls))])
			return
		write_start_order(other.x, cls, member.name, method_args(name, found, what.get("args", []), line), line)
	elif method in StgLibrary.ENEMY_ORDERS:
		write_mover_order(other.x, "enemy_x(%s)" % other.x, method, node)
	elif cls != "" and not find_method(cls, method).is_empty():
		err(line, "another enemy runs its methods by itself: %s(%s(...))" % [node.path.trim_suffix(method) + "start", method])
	elif cls != "" and visibility.find(cls, method, "methods", line).get("hidden", "") != "":
		err(line, visibility.find(cls, method, "methods", line).hidden)
	elif StgLibrary.RENAMED.has(method):
		err(line, "%s is now called %s" % [method, StgLibrary.RENAMED[method]])
	else:
		err(line, "an enemy can't be told to %s()%s (it can: start, %s)" % [method, did_you_mean(method, ["start"] + StgLibrary.ENEMY_ORDERS), ", ".join(StgLibrary.ENEMY_ORDERS)])

# An order to another enemy, or to the player. x: where it is
func write_mover_order(who: String, x: String, method: String, node: Dictionary) -> void:
	var rule: Array = StgLibrary.FUNCTIONS[method]
	mover = x
	var values := bind(rule[0], node.args, node.line, node.path)
	mover = "$SELFX"
	if values.get("wait", "0") != "0":
		err(node.line, "wait=true is for this enemy's own moves: use %s" % ("wait(%s)" % "..." if method in TURNS_WITH_WAIT else "wait_until(!%s.is_moving)" % node.path.trim_suffix("." + method)))
	write_template(template_of(rule, values), values, node.args, rule[0], node.line, "EOR %s\n" % who)

# Another enemy starts a method: the version of its own class, which can be one
# that extends the class the script knows, or that has the interface it knows
func write_start_order(who: String, cls: String, name: String, args: Array, line: int) -> void:
	var has_own := classes.has(cls) and not is_abstract(cls)   # something can be this very class
	var end := ""
	for c in classes:
		if c == cls or is_abstract(c) or not cls in kinds_of(c) or not classes[c].kind in StgLibrary.ENEMY_KINDS + ["Stage"] \
				or (has_own and not replaces_methods(c, cls)):
			continue
		if end == "":
			end = new_label("started")
		var other := new_label("other")
		emit("JMP %s (enemy_class(%s) != %d)" % [other, who, class_number(c)], line)
		emit(ecl_call(["ETG", who, thread_label(unit_of(c), name)], args), line)
		emit("JMP %s\n%s:" % [end, other], line)
	if has_own:
		emit(ecl_call(["ETG", who, thread_label(unit_of(cls), name)], args), line)
	if end != "":
		emit(end + ":", line)

# Test for a class with its own version of a method of a class it extends. (Any
# of them: the one that's started may call it)
func replaces_methods(cls: String, from: String) -> bool:
	var names := method_names(from).filter(func(m): return not m in StgLibrary.ENGINE_METHODS[classes[from].kind])
	return names.any(func(m): return find_method(cls, m)[0] != find_method(from, m)[0])

# Explains a call that means nothing
func unknown_call(node: Dictionary, known: Array) -> void:
	var name: String = node.path
	var short := name.get_slice(".", name.get_slice_count(".") - 1)
	if StgLibrary.RENAMED.has(short):
		err(node.line, "%s is now called %s" % [short, StgLibrary.RENAMED[short]])
	elif StgLibrary.SHOTS.has(name):
		err(node.line, "bullets are fired from their class: Rice.%s(...)" % name)
	elif StgLibrary.MATH.has(name) or name in SPECIAL_MATH:
		err(node.line, "%s() gives a value: use it in an expression" % name)
	elif classes.has(name):
		err(node.line, "%s does nothing on its own%s" % [name, ": spawn(%s(), at=...)" % name if classes[name].kind in StgLibrary.ENEMY_SIDE else (": run(%s()), or start(%s())" % [name, name] if is_pattern(name) else (": fire_along(%s(), ...) or move_along(%s(), ...)" % [name, name] if classes[name].kind == "Curve" else ""))])
	elif side == Side.SHOT and StgLibrary.BOMB_FUNCTIONS.has(name):
		err(node.line, "%s() is for bombs" % name)
	elif side != Side.ENEMY and (StgLibrary.FUNCTIONS.has(name) or name in SPECIAL):
		err(node.line, "%s() isn't for shot types and bombs" % name)
	elif StgLibrary.STEPS.has(name):
		err(node.line, "%s() is for a bullet's main() (or Rice.all.%s(...))" % [name, name])
	else:
		known = known + StgLibrary.TALK.keys() + (method_names(unit.cls) if not unit.is_empty() else [])
		err(node.line, "unknown function %s()%s" % [name, did_you_mean(name, known)])

# A function of a shot type or a bomb
func write_player_call(node: Dictionary) -> void:
	if at_bomb_end and node.path == "wait":
		err(node.line, "on_end can't wait: the bomb is over")
		return
	for table in [StgLibrary.PLAYER_FUNCTIONS, StgLibrary.BOMB_FUNCTIONS if side == Side.BOMB else {}]:
		if table.has(node.path):
			emit(table[node.path][1].format(bind(table[node.path][0], node.args, node.line, node.path)), node.line)
			return
	unknown_call(node, StgLibrary.PLAYER_FUNCTIONS.keys() + StgLibrary.BOMB_FUNCTIONS.keys())

# Rice.fire_ring(...), Rice.all.freeze(...), YinYangOrb.fire(...)
func write_class_call(cls: String, node: Dictionary) -> void:
	var line: int = node.line
	var kind: String = classes[cls].kind
	var method: String = node.path.substr(cls.length() + 1)
	if kind == "PlayerShot":
		if side == Side.ENEMY:
			err(line, "%s is a shot of the player's: an enemy fires Bullet classes" % cls)
		elif method != "fire":
			err(line, "a PlayerShot only has fire()")
		else:
			write_player_shot(cls, node)
	elif kind != "Bullet":
		err(line, "%s isn't a Bullet class" % cls)
	elif side != Side.ENEMY:
		err(line, "%s is a Bullet: a shot type or a bomb fires PlayerShot classes" % cls)
	elif method.begins_with("all."):
		write_group_call(cls, method.substr(4), node)
	elif StgLibrary.SHOTS.has(method):
		write_shot(cls, method, node)
	else:
		err(line, "a Bullet has no %s()%s" % [method, did_you_mean(method, StgLibrary.SHOTS.keys())])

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
			emit("TKA", line)
			write_clock(line)   # not the one that ends the attack
		"end_attack":
			if unit.has("bottom"):
				emit("EHS %s\nPAU 1" % unit.bottom, line)
			elif not unit.get("is_checked", false):
				err(line, "end_attack() is for the attacks of a boss")
		"wait_until":
			var given := bind_nodes("int condition", node.args, line, node.path)
			if not given.has("condition"):
				err(line, "wait_until needs a condition, like enemy_count == 0")
				return
			var top := new_label("until")
			var done := new_label("done")
			emit(top + ":", line)
			var test: String = condition(given.condition).x
			if classes[unit.cls].kind == "Stage":   # skipping to a section: nobody is there to make it happen
				test = "((%s) || $SKIPPING)" % test
			emit("JMP %s %s" % [done, test], line)
			emit("PAU 1\nJMP %s\n%s:" % [top, done], line)
		"send", "wait_for_message":
			var values := bind("text message", node.args, line, node.path)
			var number := message_number(values.message, line, sent if node.path == "send" else awaited)
			if node.path == "send":
				emit("MSG " + number, line)
				return
			var top := new_label("listen")
			emit("%s:\nPAU 1\nJMP %s (got_message(%s) == 0)" % [top, top, number], line)
		"wait_for_beat":
			var beats := 256
			if not node.args.is_empty():
				var number: Dictionary = node.args[0].value
				if node.args.size() > 1 or number.get("n") != "number" or not number.unit in ["", "x"] or number.v <= 0:
					err(line, "wait_for_beat takes a number of beats: wait_for_beat(4) waits for the next group of 4")
					return
				beats = maxi(roundi(number.v * 256.0), 1)
			emit("PAU to_beat(%d)" % beats, line)
		"load_map":
			write_map(node)
		"restart_from":
			var from: String = "" if node.args.is_empty() else bind("text section", node.args, line, node.path).section
			if from != "":
				restarts[from] = line
			emit("RST | \"%s\"\nPAU 1" % from, line)
		"go_to":
			var cls: String = only_argument(node).get("path", "")
			if not classes.has(cls) or classes[cls].kind != "Stage":
				err(line, "go_to needs a class that extends Stage%s" % did_you_mean(cls, classes.keys().filter(func(c): return classes[c].kind == "Stage")))
				return
			emit("NXT %s\nPAU 1" % entry_label(cls, []), line)
		"keep_value":
			var values := bind("text name, int value", node.args, line, node.path)
			emit("KEP %d %s" % [values.name.hash() & 0x3FFFFFFF, values.value], line)
		"section":
			if classes[unit.cls].kind != "Stage":
				err(line, "section() is for a stage")
				return
			var name: String = bind("text name", node.args, line, "section").name
			sections[name.trim_prefix("\"").trim_suffix("\"")] = line
			emit("SEC " + name, line)
		"wait_for_move":
			var top := new_label("moving")
			var done := new_label("done")
			emit("%s:\nJMP %s ($MOVING == 0)\nPAU 1\nJMP %s\n%s:" % [top, done, top, done], line)

# An ECL instruction with a list of arguments
static func ecl_call(start: Array, args: Array) -> String:
	return " ".join(PackedStringArray(start + args))

# The ECL of a library function: another one when it's given a Curve class
static func template_of(rule: Array, values: Dictionary) -> String:
	return rule[2] if values.get("curve") == "" else rule[1]

# Writes a library function's ECL. Lines starting with ?a|b need a or b given.
# before: text to put before each line
func write_template(template: String, values: Dictionary, args: Array, signature: String, line: int, before := "") -> void:
	for text in template.split("\n"):
		if text.begins_with("?"):
			var wanted := text.get_slice(" ", 0).substr(1).split("|")
			text = text.substr(text.find(" ") + 1)
			var given := bind_nodes(signature, args, line, "")
			if not Array(wanted).any(func(w): return given.has(w)):
				continue
		emit(before + text.format(values), line)

# What a laser can't do, among the movement settings its class has or it's given
func check_laser_moves(cls: String, method: String, node: Dictionary) -> void:
	for name in StgLibrary.NOT_FOR_LASERS[method]:
		if not get_setting(cls, name).is_empty() or node.args.any(func(a): return a.name == name):
			var what: String = { "bounces": "bounce", "wraps": "wrap around the field", "gravity": "fall", "turn": "turn that way", "acceleration": "accelerate" }[name]
			if method == "fire_beam":
				err(node.line, "a beam can't %s: use fire_laser%s" % [what, ", or spin=" if name == "turn" else ""])
			else:
				err(node.line, "a straight laser can't %s: use fire_curved_laser" % what)

# Rice.fire_ring(8, speed=2px, at=, color=): the bullet's setup first, if it
# isn't already set
func write_shot(cls: String, method: String, node: Dictionary) -> void:
	var line: int = node.line
	var rule: Array = StgLibrary.SHOTS[method]
	var fields := given_fields(cls, line)
	if method in StgLibrary.LASERS and not class_fields(cls).is_empty():
		err(line, "a laser can't carry values: %s has fields" % cls)
	if method in StgLibrary.LASERS and str(find_method(cls, "main")).contains('"path": "move_along"'):
		err(line, "a laser can't follow a curve: %s does" % cls)
	if method in StgLibrary.LASERS:
		check_laser_moves(cls, method, node)
	if method in StgLibrary.LASERS and not get_setting(cls, "trail").is_empty():
		err(line, "a laser leaves no trail: %s has one" % cls)
	if method in StgLibrary.LASERS and not get_setting(cls, "hp").is_empty():
		err(line, "a laser can't be shot down: %s has an hp" % cls)
	var split := split_settings(node.merged({ "args": open_args(cls, node.args, line) }, true), rule[0], StgLibrary.BULLET_SETTINGS, fields)
	var at := {}
	if not split.at.is_empty():
		at = eval_as("Point", split.at)
		need("Point", at, line, "at")
	var values := bind(rule[0], split.args, line, node.path)
	var setup := bullet_ecl(cls, split.settings, line)   # last: a method called above may fire too
	if setup.text != style_now or not setup.c:
		emit(setup.text, line)
	style_now = setup.text if setup.c else ""
	if not at.is_empty():
		emit("SFR 1 %s %s" % [at.x, at.get("y", "0")], line)
	write_template(template_of(rule, values), values, split.args, rule[0], line)
	if not at.is_empty():
		emit("SFR 0", line)

# Arguments of one of the script's methods (find_method), in order
func method_args(name: String, found: Array, args: Array, line: int) -> Array:
	var params: Array = found[1].params
	var given := bind_nodes(", ".join(params.map(func(p): return "%s %s" % [p.type, p.name])), args, line, name)
	var list := []
	for p in params:
		var v: Dictionary
		if given.has(p.name):
			v = eval_as(p.type, given[p.name])
		elif not p.default.is_empty():   # its value is written in the method's class
			var here := scope
			scope = class_scope(found[0]) if found[0] != "" else globals
			v = eval_as(p.type, p.default)
			scope = here
		else:
			v = bad(line, "%s needs %s: %s" % [name, p.name, wanted_text(p.type)])
		need(p.type, v, line, p.name)
		list.append(v.x)
	return list

# start(spiral), start(spiral(3px, turn=7deg)), start(Flower(petals=7)): a
# method or a pattern that runs at the same time
func write_start(node: Dictionary) -> void:
	var target := only_argument(node)
	var name: String = target.get("path", "").trim_prefix("this.")
	if in_event:
		err(node.line, "a bullet can't start a method")
		return
	if classes.has(name) and is_pattern(name):
		var call := read_pattern(name, target, node.line)
		var thread: String = call.label + "__thread"
		if not entries.has(thread):
			entries[thread] = thread
			queue.append(write_pattern_thread.bind(thread, call.label, call.args.size(), dialogue_start(name), node.line))
		emit(ecl_call(["TGO", thread], call.args), node.line)
		return
	var found := find_method(unit.cls, name)
	if found.is_empty():
		err(node.line, "start needs a method of this class, like start(This.spiral), or a pattern%s" % did_you_mean(name, method_names(unit.cls) + pattern_names()))
		return
	if unit.kept > 0:
		err(node.line, "a pattern's methods share its fields, so they run one after the other: make %s a Pattern of its own to start it" % name)
		return
	emit(ecl_call(["TGO", thread_label(unit, name)], method_args(name, found, target.get("args", []), node.line)), node.line)

# Writes a pattern started on its own: run, then over
func write_pattern_thread(thread: String, label: String, params: int, dialogue: String, line: int) -> void:
	emit(thread + ":", line)
	if dialogue != "":
		emit(dialogue, line)
	emit(ecl_call(["CAL", label], range(params).map(func(i): return "$%d" % (FIRST_LOCAL + i))), line)
	if dialogue != "":
		emit("DLG 0", line)
	emit("TEN", line)

# What starts a dialogue, "" for a pattern
func dialogue_start(cls: String) -> String:
	if classes[cls].kind != "Dialogue":
		return ""
	return "DLG 1" if setting_value(cls, "is_interactive").x != "0" else "DLG 2"

# run(Flower(petals=7)): goes on when the pattern is over
func write_run(node: Dictionary) -> void:
	var target := only_argument(node)
	var name: String = target.get("path", "")
	if not classes.has(name) or not is_pattern(name):
		var method := name.trim_prefix("this.")
		err(node.line, "run needs a pattern, like run(Flower())%s" % (": a method is just called, This.%s();" % method if not find_method(unit.cls, method).is_empty() else did_you_mean(name, pattern_names())))
		return
	var call := read_pattern(name, target, node.line)
	var starts: bool = classes[name].kind == "Dialogue" and classes[unit.cls].kind != "Dialogue"   # not a part of another one
	if starts and in_event:
		err(node.line, "a bullet can't start a dialogue")
	if starts:
		emit(dialogue_start(name), node.line)
	emit(ecl_call(["CAL", call.label], call.args), node.line)
	if starts:
		emit("DLG 0", node.line)
	style_now = ""

# Test for a class that run() takes: a Pattern or a Dialogue
func is_pattern(cls: String) -> bool:
	return classes[cls].kind in StgLibrary.PATTERNS

# The classes that extend Pattern (or Dialogue)
func pattern_names() -> Array:
	return classes.keys().filter(func(c): return is_pattern(c))

# Flower(petals=7): { label, args (the values that change during the game) }
func read_pattern(cls: String, target: Dictionary, line: int) -> Dictionary:
	var types := {}
	var fields := given_fields(cls, line)
	for name in fields:
		types[name] = var_type(fields[name].type, fields[name].line)
	var given := []
	var args := []
	var nodes := bind_nodes(", ".join(types.keys().map(func(n): return "%s %s" % [types[n], n])), open_args(cls, target.get("args", []), line), line, cls)
	for name in nodes:
		var v := eval_as(types[name], nodes[name])
		need(types[name], v, line, name)
		given.append({ "name": fields[name].name, "x": v.x if v.c else "$%d" % args.size() })
		if not v.c:
			args.append(v.x)
	if args.size() > MAX_PARAMS:
		err(line, "%d values that change during the game: %d at most" % [args.size(), MAX_PARAMS])
		return { "label": pattern_label(cls, []), "args": [] }
	return { "label": pattern_label(cls, given), "args": args }

# print("phase", phase): texts and values, shown in the card tester
func write_print(node: Dictionary) -> void:
	var text := PackedStringArray()
	var values := []
	for a in node.args:
		if a.value.get("n") == "text":
			if a.value.t.contains("#"):
				err(node.line, "a text can't contain #")
			text.append(a.value.t)
			continue
		var v := eval(a.value)
		if v.t in OBJECT_TYPES or v.t in ["class", "place", "text", "Sprite"]:
			err(node.line, "a %s can't be printed" % v.t)
			return
		if a.name != "":
			text.append(a.name + " =")
		if v.t == "Point":
			text.append("({%d:Length}, {%d:Length})" % [values.size(), values.size() + 1])
			values.append_array([v.x, v.y])
		else:
			var type: String = v.t.get_slice(":", 0)
			if enums.has(type):   # print_value writes their names
				type += "=" + ",".join(enums[type].values)
			text.append("{%d:%s}" % [values.size(), type])
			values.append(v.x)
	if values.size() > EclActions.PRINT_VALUES:
		err(node.line, "print shows %d values at most (a point is two)" % EclActions.PRINT_VALUES)
		return
	emit("%s | %s" % [ecl_call(["PRT"], values), " ".join(text)], node.line)

# What a call is about: its first argument, a name or a call ({} if it isn't one)
func only_argument(node: Dictionary) -> Dictionary:
	if node.args.is_empty() or node.args[0].name != "" or not node.args[0].value.get("n") in ["name", "call"]:
		return {}
	if node.path == "start" and node.args.size() > 1:
		err(node.line, "the values go to the method: start(%s(...))" % node.args[0].value.path)
	return node.args[0].value

# spawn(Fairy(turn=3deg), at=(60px, -16px)), summon(...). Gives back the type
# of who comes ("?" after an error)
func write_spawn(node: Dictionary) -> String:
	var line: int = node.line
	var who := only_argument(node)
	var cls: String = who.get("path", "")
	if not classes.has(cls) or not classes[cls].kind in StgLibrary.ENEMY_KINDS + StgLibrary.ATTACKS:
		err(line, "%s needs a class that extends Enemy or Boss, like %s(Fairy, at=(60px, -16px))%s" % [node.path, node.path, did_you_mean(cls, classes.keys())])
		return "?"
	var is_boss: bool = not classes[cls].kind in StgLibrary.THINGS
	check_fought_alone(cls, line)
	if is_boss and node.path == "summon":
		err(line, "a boss can't be summoned: use spawn")
		return "?"
	var place := "$CX -8192"   # a boss comes from above the field
	var nodes := bind_nodes("class who, Point at", node.args, line, node.path)
	if nodes.has("at"):
		var at := eval_as("Point", nodes.at)
		need("Point", at, line, "at")
		place = "%s %s" % [at.x, at.get("y", "0")]
	elif not is_boss:
		err(line, "%s needs at: %s" % [node.path, wanted_text("Point")])

	var values := spawn_values(cls, who.get("args", []), line)
	var label := entry_label(cls, values.given)
	if node.path == "summon":
		emit(ecl_call(["ENM", place, values.hp, label], values.params), line)
	else:
		emit(ecl_call(["EBS" if is_boss else "ESP", label, place, values.hp], values.params), line)
	return "Enemy" if classes[cls].kind in StgLibrary.ATTACKS else enemy_type(cls)

# The values given to a class that comes in, Fairy(turn=3deg): its settings by
# name, its fields also in order (the ones that can be used here). { hp, given (see entry_label), params }
func spawn_values(cls: String, args: Array, line: int) -> Dictionary:
	var kind: String = classes[cls].kind
	var types := {}
	var fields := given_fields(cls, line)
	for name in fields:
		types[name] = var_type(fields[name].type, fields[name].line)
	var order := types.keys()
	for p in StgLibrary.signature(StgLibrary.CLASSES[kind]):
		types[p.name] = p.type
	var hp: String = "1000" if not kind in StgLibrary.THINGS else ("0" if kind == "Item" else setting_value(cls, "hp").x)
	var given := []
	var params := []
	var next := 0
	for a in open_args(cls, args, line):
		var name: String = a.name
		if name == "":
			if next >= order.size():
				err(line, "%s has %d field(s)" % [cls, order.size()])
				break
			name = order[next]
			next += 1
		if not types.has(name):
			err(line, "%s has no field or setting %s%s" % [cls, name, did_you_mean(name, types.keys())])
			continue
		if kind in StgLibrary.ATTACKS or name == "position":
			err(line, "%s can't be given here: make a class that extends %s" % [name, cls])
			continue
		var v := eval_as(types[name], a.value)
		need(types[name], v, line, name)
		if name == "hp":
			hp = v.x
		elif v.c or v.t == "text":
			given.append({ "name": fields[name].name if fields.has(name) else name, "x": v.x })
		else:
			given.append({ "name": fields[name].name if fields.has(name) else name, "x": "$%d" % params.size() })
			params.append(v.x)
	if params.size() > MAX_PARAMS:
		err(line, "%d values that change during the game: %d at most" % [params.size(), MAX_PARAMS])
	return { "hp": hp, "given": given, "params": params }

# load_map(Cave, start=(0px, 0px)): its text, then what each letter is. The
# ECL's letters are A, B, C... in the order they're found
func write_map(node: Dictionary) -> void:
	var line: int = node.line
	var nodes := bind_nodes("class map, Point start", node.args, line, node.path)
	var cls: String = nodes.get("map", {}).get("path", "")
	if not classes.has(cls) or classes[cls].kind != "Map":
		err(line, "load_map needs a class that extends Map%s" % did_you_mean(cls, classes.keys()))
		return
	var start := eval_as("Point", nodes.start) if nodes.has("start") else { "t": "Point", "x": "0", "y": "0" }
	need("Point", start, line, "start")
	var given := get_setting(cls, "rows")
	if given.is_empty() or given.value.get("n") != "list" or given.value.items.is_empty() or given.value.items.any(func(i): return i.get("n") != "text"):
		err(classes[cls].line, "a map needs its rows, as texts: rows = [\"####\", \"#..#\"];")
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
		err(given.line, "the rows of a map all have the same length: fill them with . for empty squares")
		return
	if letters.length() > TerrainState.MAX_LETTERS:
		err(given.line, "a map has %d different letters at most" % TerrainState.MAX_LETTERS)
		return
	emit("TMP %s %s %s %s | %s" % [setting_value(cls, "tile").x, setting_value(cls, "bullets").x, start.x, start.get("y", "0"), "/".join(rows)], line)
	for k in letters.length():
		if letters[k] == "#":
			emit("TLW %d %s" % [k, setting_value(cls, "wall").x], line)
			continue
		var is_what := get_setting(cls, letters[k])
		if is_what.is_empty():
			err(given.line, "the map has a letter %s: say what it is, like %s = Fairy; (or %s = Surface.BRICK_WALL; for a wall)" % [letters[k], letters[k], letters[k]])
			continue
		var who: String = is_what.value.get("path", "")
		if classes.has(who) and classes[who].kind in StgLibrary.THINGS:
			var values := spawn_values(who, is_what.value.get("args", []), is_what.line)
			if not values.params.is_empty():
				err(is_what.line, "what's on a map can only be given values that don't change")
			emit("TLE %s %d %s" % [entry_label(who, values.given), k, values.hp], line)
		else:
			var v := eval(is_what.value)
			need("Surface", v, is_what.line, letters[k])
			emit("TLW %d %s" % [k, v.x], line)

# Knife.all.freeze(60f), Knife.all.aim_at_player(speed=3px): the bullets
# already fired of a class, and of the classes that extend it. left.freeze(60f):
# the bullets fired into a Group. who: the class or the Group
func write_group_call(who: String, method: String, node: Dictionary) -> void:
	var line: int = node.line
	var rule: Array
	if method == "move_along":
		err(line, "move_along is for a bullet's main")
		return
	if method == "vanish":
		err(line, "to remove bullets already fired: %s" % node.path.trim_suffix("vanish") + "clear()")
		return
	if StgLibrary.GROUP_METHODS.has(method):
		rule = StgLibrary.GROUP_METHODS[method]
	elif StgLibrary.STEPS.has(method):
		rule = [StgLibrary.STEPS[method][0], "XSQ {group} " + StgLibrary.STEPS[method][1]]
	else:
		err(line, "%s has no %s()%s" % [node.path.trim_suffix("." + method), method, did_you_mean(method, StgLibrary.GROUP_METHODS.keys() + StgLibrary.STEPS.keys())])
		return
	var values := bind(rule[0], node.args, line, node.path)
	var numbers := []
	var group: String = find_name(who).v.x if is_group(who) else ""
	if group == "":
		numbers = groups.keys().filter(func(c): return who in parents(c)).map(func(c): return groups[c])
	for tag in tagged:
		var cls: String = tag.get_slice(" ", 0)
		if tag.get_slice(" ", 1) == group or (group == "" and who in parents(cls)):
			numbers.append(group_number(cls, tag.get_slice(" ", 1), line))
	if numbers.is_empty() and group != "":
		empty_groups[who] = line
	for number in numbers:
		values["group"] = str(number)
		emit(rule[1].format(values), line)

# Test for the name of a Group
func is_group(name: String) -> bool:
	var entry := find_name(name)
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
				err(line, "%s takes %d value(s) at most" % [what, params.size()])
				break
			name = params[next].name
		elif not params.any(func(p): return p.name == name):
			err(line, "%s has no %s=%s" % [what, name, did_you_mean(name, params.map(func(p): return p.name))])
			continue
		if given.has(name):
			err(line, "%s is given twice to %s" % [name, what])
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
				err(line, "%s needs %s: %s" % [what, p.name, wanted_text(p.type)])
				values[p.name] = "0"
			continue
		var v := eval_as(p.type, given[p.name])
		need(p.type, v, line, p.name)
		match v.t:
			"Point": values[p.name] = "%s %s" % [v.x, v.y]
			"Bezier": values[p.name] = curve_ecl(v, what.ends_with("move_along"), line)
			"Text" when p.type == "text":
				if not what.get_slice(".", what.get_slice_count(".") - 1) in ["say", "draw_text"]:
					err(line, "%s needs its %s in quotes, not in a variable" % [what, p.name])
				values[p.name] = text_in_ecl(v, line)
			"Curve":   # template_of
				emit(shape_ecl(v, line), line)
				values[p.name] = ""
			_: values[p.name] = v.x
	return values

# ---------------------------------------------------------------------------
# Bullets and curves
# ---------------------------------------------------------------------------

# The ECL that sets up a Bullet class, some settings changed: { text, c }
func bullet_ecl(cls: String, changed: Dictionary, line: int) -> Dictionary:
	var fields := bullet_fields(cls, changed, line)
	var settings := class_settings(cls, changed, line, fields)
	var values: Dictionary = settings.values
	var given: Dictionary = settings.given
	var constant: bool = settings.c
	values["trail_varies"] = " 1" if given.has("trail") and has_random(values.trail.trim_suffix("__trail")) else ""
	if not given.has("shape") or not given.has("color"):
		err(classes[cls].line, "%s needs a shape and a color: shape = Shape.RICE; color = Color.RED;" % cls)
		return { "text": "BST 0 0", "c": true }
	if given.has("bounces") and given.has("wraps"):
		err(line, "a bullet can bounce or wrap, not both")
	if given.has("bounce_from") and not given.has("bounces"):
		err(line, "bounce_from needs bounces: give %s bounces = 1; (or more)" % cls)

	var text := PackedStringArray()
	var resets := classes.values().any(func(c): return c.kind == "Bullet" and not c.methods.is_empty())
	resets = resets or classes.keys().any(func(c): return classes[c].kind == "Bullet" and not class_fields(c).is_empty())
	for rule in StgLibrary.STYLE_BEHAVIORS:
		resets = resets or rule[0].any(func(n): return setting_names.has(n) and n != "hp")   # enemies have an hp too
	resets = resets or bullets_have_hp or classes.values().any(func(c): return c.kind == "Bullet" and c.settings.has("hp"))
	if resets:
		text.append("BRS")
	text.append(StgLibrary.STYLE_LOOK.format(values))
	for rule in StgLibrary.STYLE_BEHAVIORS:
		if rule[0].any(func(n): return given.has(n)):
			text.append(rule[1].format(values))
	for rule in StgLibrary.STYLE_KEPT:
		if rule[0].any(func(n): return setting_names.has(n)):
			text.append(rule[1].format(values))
	var number := group_number(cls, values.group, line)
	if not groups.is_empty() or not tagged.is_empty():
		text.append("BGP %d" % number)
	if not fields.is_empty():
		var carried := PackedStringArray(class_fields(cls).map(func(f): return fields[f.name].v.x))
		constant = constant and not "".join(carried).contains("$")
		text.append("BVL " + " ".join(carried))
	if not find_method(cls, "on_burst").is_empty():
		text.append("BEV " + thread_label(bullet_unit(cls), "on_burst", true))
	var death := find_method(cls, "on_death")
	if not death.is_empty():
		if not given.has("hp"):
			err(death[1].line, "on_death runs when a bullet is shot down: give %s an hp = 5; (or another amount)" % cls)
		text.append("BDE " + thread_label(bullet_unit(cls), "on_death", true))
	var bounce := find_method(cls, "on_bounce")
	if not bounce.is_empty():
		if not given.has("bounces"):
			err(bounce[1].line, "on_bounce needs walls to bounce on: give %s bounces = 1; (or more)" % cls)
		text.append("BWE " + thread_label(bullet_unit(cls), "on_bounce", true))

	var touch := find_method(cls, "on_touch")
	if not touch.is_empty() and touch[1].params.size() == 1:
		text.append("BTC %d %s" % [group_bits(touch[1].params[0].type), thread_label(bullet_unit(cls), "on_touch", true)])

	var steps := []
	var main := find_method(cls, "main")
	if not main.is_empty():
		read_steps(main[0], main[1].body, steps)
	if steps.size() > BulletState.MAX_STEPS:
		err(main[1].line, "a bullet has %d steps at most, %s has %d" % [BulletState.MAX_STEPS, cls, steps.size()])
	var here := scope
	for item in steps:
		var name: String = item.node.path
		if name.begins_with("burst") and find_method(cls, "on_burst").is_empty():
			err(item.node.line, "%s() runs on_burst: give %s a void on_burst() { }" % [name, cls])
		if name == "vanish" and not find_method(cls, "on_burst").is_empty():
			err(item.node.line, "%s has an on_burst: burst() runs it, or leave on_burst out to just vanish" % cls)
		scope = { "names": fields, "up": class_scope(item.cls) }
		if name == "move_along":
			var path := follow_ecl(item.node)
			constant = constant and not path.contains("$")
			text.append(path)
			continue
		var step: String = StgLibrary.STEPS[name][1].format(bind(StgLibrary.STEPS[name][0], item.node.args, item.node.line, name))
		constant = constant and not step.contains("$") and not step.contains("rand(")
		text.append("BSQ " + step)
	scope = here
	return { "text": "\n".join(text), "c": constant }

# The label that sets up the bullets of a trail, "" for null
func trail_label(cls: String, value: Dictionary, line: int) -> String:
	var name: String = value.get("path", "")
	if name == "null":
		return ""
	if not classes.has(name) or classes[name].kind != "Bullet":
		err(line, "trail needs a Bullet class, like trail = Spark;")
		return ""
	# What it leaves may leave something too, but not itself: there'd be no end
	var left := name
	var seen := []
	while left != "" and not left in seen:
		if left == cls:
			err(line, "%s would leave itself behind, again and again: use another class for the trail" % cls)
			return ""
		seen.append(left)
		left = get_setting(left, "trail").get("value", {}).get("path", "")
	var label := name + "__trail"
	if not trails.has(label):
		trails[label] = true
		queue.append(write_trail.bind(label, name, line))
	return label

# Test for random values in a Bullet class: each of its bullets is set up on its own
func has_random(cls: String) -> bool:
	for c in parents(cls):
		if str([classes[c].settings, classes[c].fields, classes[c].methods.get("main", {})]).contains("random"):
			return true
	return false

# Writes what sets up the bullets of a trail (BTR)
func write_trail(label: String, cls: String, line: int) -> void:
	begin_routine(bullet_unit(cls), cls, globals, "TEN", true)
	emit(label + ":", line)
	emit(bullet_ecl(cls, {}, line).text, line)
	emit("TEN", line)

# The fields of a bullet being fired, as names its settings and its main can
# use. A value that isn't a plain one is worked out once, in a variable
func bullet_fields(cls: String, changed: Dictionary, line: int) -> Dictionary:
	var names := {}
	var here := scope
	for f in class_fields(cls):
		var found: Dictionary = changed.get(f.name, get_setting(cls, f.name))
		if found.is_empty():
			found = { "value": f.value, "line": f.line, "cls": cls }
		scope = found.scope if found.has("scope") else class_scope(found.cls)
		var v := eval(found.value)
		scope = here
		var type := var_type(f.type, f.line)
		need(type, v, found.line, f.name)
		if not v.c and not v.x.trim_prefix("$").is_valid_int():
			var temp := new_temp(line)
			emit("%s = %s" % [temp, v.x], line)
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
			var here := scope
			scope = class_scope(cls)
			var count := eval(node.count)
			scope = here
			if not count.x.is_valid_int():
				err(node.line, "a bullet can only repeat a fixed number of times")
				continue
			for i in mini(count.x.to_int(), BulletState.MAX_STEPS + 1):
				read_steps(cls, node.body, list)
		elif node.n == "call" and path == "super.main":
			var above := find_method(classes[cls].parent, "main")
			if above.is_empty():
				err(node.line, "%s has no main()" % classes[cls].parent)
			else:
				read_steps(above[0], above[1].body, list)
		elif node.n == "call" and StgLibrary.STEPS.has(path.trim_prefix("this.")):
			list.append({ "node": { "path": path.trim_prefix("this."), "args": node.args, "line": node.line }, "cls": cls })
		elif node.n == "call" and StgLibrary.RENAMED.has(path):
			err(node.line, "%s is now called %s" % [path, StgLibrary.RENAMED[path]])
		elif node.n == "call":
			err(node.line, "a bullet has no %s()%s (it has %s)" % [path, did_you_mean(path, StgLibrary.STEPS.keys()), ", ".join(StgLibrary.STEPS.keys())])
		else:
			err(node.line, "a bullet's main is a fixed list of steps: no variables, if or endless loops (thousands of bullets run it at once)")

# Rose(petals=5): the ECL that makes it this thread's curve
func shape_ecl(curve: Dictionary, line: int) -> String:
	var cls: String = curve.cls
	var types := {}
	var fields := given_fields(cls, line)
	for name in fields:
		types[name] = var_type(fields[name].type, fields[name].line)
	var settings: String = StgLibrary.CLASSES.Curve
	var signature := ", ".join(types.keys().map(func(n): return "%s %s" % [types[n], n]) + [settings])
	var nodes := bind_nodes(signature, open_args(cls, curve.args, line), line, cls)
	var changed := {}
	for p in StgLibrary.signature(settings):
		if nodes.has(p.name):
			changed[p.name] = { "value": nodes[p.name], "scope": curve.scope }
			nodes.erase(p.name)
	var ends := class_settings(cls, changed, line)
	var given := []
	var args := []
	var here := scope
	scope = curve.scope
	for name in nodes:
		var v := eval_as(types[name], nodes[name])
		need(types[name], v, line, name)
		given.append({ "name": fields[name].name, "x": v.x if v.c else "$%d" % args.size() })
		if not v.c:
			args.append(v.x)
	scope = here
	if args.size() > MAX_PARAMS:
		err(line, "%d values that change during the game: %d at most" % [args.size(), MAX_PARAMS])
		return ""
	return ecl_call(["CRV", curve_label(cls, given), ends.values.start, ends.values.end], args)

# The points of a Bezier as ECL: 8 numbers, or 6 to move along it (it starts
# from where the enemy is)
func curve_ecl(curve: Dictionary, moving: bool, line: int) -> String:
	var text := PackedStringArray()
	var here := scope
	scope = curve.scope
	for i in 4:
		var v := eval_as("Point", curve.points[i])
		need("Point", v, line, "point %d of the curve" % (i + 1))
		if moving and i == 0:
			if v.t == "Point" and v.x != mover:
				err(line, "move_along starts from where the enemy is: the curve's first point must be %s" % ({ "$SELFX": "This", "$PX": "Player" }.get(mover, "that enemy")))
			continue
		text.append("%s %s" % [v.x, v.get("y", "0")])
	scope = here
	return " ".join(text)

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
	if type in ["Task", "Laser"] and v.t == "null":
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
	if texts.get(number, v.x) != v.x:
		return bad(1, "\"%s\" and \"%s\" can't both be kept in variables: change a letter" % [v.x, texts[number]])
	texts[number] = v.x
	return { "t": "Text", "x": str(number), "c": true }

# A text for an instruction: as it is, or the variable it's read from
func text_in_ecl(v: Dictionary, line: int) -> String:
	if v.t != "Text":
		return v.x
	var kept: String = v.x
	if not kept.begins_with("$") or not kept.substr(1).is_valid_int():
		kept = new_temp(line)
		emit("%s = %s" % [kept, v.x], line)
	return "{%s}" % kept

# Where an enemy kept in a variable is, as a point (other values: unchanged)
func place_of(v: Dictionary) -> Dictionary:
	return { "t": "Point", "x": "enemy_x(%s)" % v.x, "y": "enemy_y(%s)" % v.x, "c": false } if is_enemy(v.t) else v

# The value of an expression
func eval(node: Dictionary) -> Dictionary:
	if is_hidden_in_boss(node):
		return bad()
	match node.n:
		"ecl": return node.v   # already a value (on_hp(50%))
		"number": return eval_number(node)
		"text":
			if node.t.strip_edges() == "" or node.t.contains("#"):
				return bad(node.line, "a text can't be empty or contain #")
			return { "t": "text", "x": node.t.strip_edges(), "c": true }
		"name": return eval_name(node)
		"call": return eval_call(node)
		"group": return { "t": "Group", "x": "%s@%d" % [node.name, node.line], "c": true }
		"point":
			var a := eval(node.a)
			var b := eval(node.b)
			need("Length", a, node.line, "the x of a point")
			need("Length", b, node.line, "the y of a point")
			return { "t": "Point", "x": a.x, "y": b.x, "c": a.c and b.c }
		"unary":
			var v := eval(node.a)
			if node.op == "!":
				need("int", v, node.line, "!")
				return { "t": "int", "x": negate(v), "c": v.c }
			if v.t == "?":
				return v
			if not v.t in StgLibrary.VALUE_TYPES and v.t != "Point":
				return bad(node.line, "a %s can't be negative" % v.t)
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
		"list": return bad(node.line, "a list has to be declared first: Color[] rainbow = [Color.RED, Color.ORANGE];")
	return bad(node.get("line", 0), "this can't be used as a value")

# Takes back what was written after out had `size` lines
func unwrite(size: int) -> void:
	out.resize(size)
	ecl_lines.resize(size)

# a && b, a || b. When b calls a method, it's only called if a leaves a doubt
func eval_logic(node: Dictionary) -> Dictionary:
	var a := eval(node.a)
	var size := out.size()
	scope = { "names": known_kinds(node.a) if node.op == "&&" else {}, "up": scope }   # left is Door && left.is_open
	var b := eval(node.b)
	scope = scope.up
	var v := binary(node.op, a, b, node.line)
	if out.size() == size or v.t == "?":
		return v
	unwrite(size)
	var done := new_label("known")
	var result := new_temp(node.line)
	emit("%s = (%s != 0)" % [result, a.x], node.line)
	emit("JMP %s (%s %s 0)" % [done, result, "==" if node.op == "&&" else "!="], node.line)
	scope = { "names": known_kinds(node.a) if node.op == "&&" else {}, "up": scope }
	emit("%s = (%s != 0)" % [result, eval(node.b).x], node.line)
	scope = scope.up
	emit(done + ":", node.line)
	return { "t": "int", "x": result, "c": false }

# left is Door: its class is one of those. False once it's gone, and for null
func eval_is(node: Dictionary) -> Dictionary:
	var who := eval(node.a)
	if who.t == "?" or who.t == "null":
		return who if who.t == "?" else bad(node.line, "null is nothing: compare with == null")
	if not is_enemy(who.t):
		return bad(node.line, "is tells what an enemy or an entity is, not %s" % wanted_text(who.t).get_slice(",", 0))
	if tested_type(node.cls) == "":
		return bad(node.line, "is needs a class that extends Enemy, Entity, Item or Boss, or an interface%s" % did_you_mean(node.cls, classes.keys() + interfaces.keys()))
	var kinds := { "Entity": StgLibrary.ENEMY_KINDS, "Enemy": ["Enemy", "Boss"], "BossTeam": ["BossTeam"], "Item": ["Item"], "Boss": ["Boss"] }
	var tests := PackedStringArray()
	for c in classes:
		if not is_abstract(c) and classes[c].kind in StgLibrary.ENEMY_KINDS and (classes[c].kind in kinds.get(node.cls, []) or node.cls in kinds_of(c)):
			tests.append("enemy_class(%s) == %d" % [who.x, class_number(c)])
	return { "t": "int", "x": "0" if tests.is_empty() else "((%s))" % ") || (".join(tests), "c": false }

# The type of something that's a Door, "" if nothing can be one
func tested_type(cls: String) -> String:
	if cls in StgLibrary.ENEMY_KINDS or interfaces.has(cls) or (classes.has(cls) and classes[cls].kind in StgLibrary.ENEMY_KINDS):
		return var_type(cls, 0)
	return ""

# What a condition says of the variables of this method, where it's true:
# after left is Door, left is a Door. body: the code it's for; a variable that
# changes in it stays what it was
func known_kinds(test: Dictionary, body := []) -> Dictionary:
	if test.get("n") == "binary" and test.op == "&&":
		return known_kinds(test.a, body).merged(known_kinds(test.b, body), true)
	if test.get("n") != "is" or test.a.get("n") != "name" or side != Side.ENEMY:
		return {}
	var entry := find_name(test.a.path)
	var type := tested_type(test.cls)
	if entry.get("k") != "var" or entry.routine != routine or type == "" or not is_enemy(entry.type) \
			or fits(type, { "t": entry.type }) or changes(body, test.a.path):
		return {}
	return { test.a.path: entry.merged({ "type": type, "is_known": true }, true) }

# Test for code that gives a variable another value
static func changes(code: Variant, path: String) -> bool:
	if code is Array:
		return code.any(func(c): return changes(c, path))
	if not code is Dictionary:
		return false
	return (code.get("n") == "assign" and code.path == path) or code.values().any(func(c): return changes(c, path))

# test ? a : b. When a or b calls a method, only the chosen one does
func eval_choice(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var test := condition(node.test)
	var size := out.size()
	var v := choose(test, eval(node.a), eval(node.b), line)
	if out.size() == size or v.t == "?":
		return v
	unwrite(size)
	var other := new_label("else")
	var done := new_label("endif")
	var result := { "t": v.t, "x": new_temp(line), "c": false }
	if v.t == "Point":
		result["y"] = new_temp(line)
	emit("JMP %s %s" % [other, negate(test)], line)
	for part in [node.a, node.b]:
		v = eval_as(result.t, part)
		emit("%s = %s" % [result.x, v.x], line)
		if result.has("y"):
			emit("%s = %s" % [result.y, v.get("y", "0")], line)
		if part == node.a:
			emit("JMP " + done, line)
			emit(other + ":", line)
	emit(done + ":", line)
	style_now = ""
	return result

# rainbow[i]: past the end, the list starts over
func eval_index(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var list := find_name(node.path.trim_prefix("this."))
	if list.get("k") == "array":
		return eval_array_item(list, node)
	if list.get("k") != "list":
		return bad(line, "%s isn't a list%s" % [node.path, did_you_mean(node.path, names_in_scope()) if list.is_empty() else ""])
	var index := eval(node.index)
	need("int", index, line, "the number of a value of " + node.path)
	var v: Dictionary
	if index.x.is_valid_int():
		v = list.items[posmod(index.x.to_int(), list.items.size())]
	else:
		v = { "t": list.type, "c": index.c, "x": "item(%s, %s)" % [index.x, ", ".join(list.items.map(func(i): return i.x))] }
		if list.type == "Point":
			if is_random(index.x) and node.member == "":   # it would be rolled twice, once for x and once for y
				return bad(line, "put the random number in a variable first, then read the list")
			v["y"] = "item(%s, %s)" % [index.x, ", ".join(list.items.map(func(i): return i.y))]
	if node.member == "":
		return v
	if v.t != "Point" or not node.member in ["x", "y"]:
		return bad(line, "a value of %s has no .%s" % [node.path, node.member])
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
				return bad(node.line, "%s: there are no parts of a frame" % node.t)
		"s":
			type = "Frames"
			value = roundi(v * 60.0)
		"x":
			type = "Scale"
			value = roundi(v * 256.0)
		"beat", "beats":
			return { "t": "Frames", "x": "beat_time(%d)" % roundi(v * 256.0), "c": false }
		"%":
			return bad(node.line, "a percentage only goes in on_hp(50%)")
		_:
			if v != floorf(v):
				return bad(node.line, "%s needs a unit (px, deg, s, x): plain numbers are whole" % node.t)
	var number := { "t": type, "x": str(value), "c": true }
	if type == "int" and value == 0:
		number["zero"] = true
	return number

# A variable, constant or built-in value
func eval_name(node: Dictionary) -> Dictionary:
	var name: String = node.path
	if name.begins_with(StgLibrary.TEAM_BOSS) and not name.contains("."):
		return team_boss(name, node.line)
	var entry := find_name(name)
	if not entry.is_empty():
		match entry.k:
			"value":
				return entry.v
			"option":
				return { "t": "place", "base": "$%d" % find_name(name + ".index").slot, "x": "0", "y": "0", "c": false }
			"other":
				return { "t": "Point", "x": "other_bullet(0)", "y": "other_bullet(1)", "c": false }
			"list", "array":
				return bad(node.line, "%s is a list: take one of its values, like %s[0]" % [name, name])
		if entry.routine != -1 and entry.routine != routine:
			return bad(node.line, other_routine_message(name))
		if entry.k == "Point":
			return { "t": "Point", "x": "$%d" % entry.x, "y": "$%d" % entry.y, "c": false }
		return { "t": entry.type, "x": "$%d" % entry.slot, "c": false }
	if side != Side.ENEMY and name == "Player":
		return { "t": "place", "base": "", "x": "0", "y": "0", "c": true }
	if name.ends_with(".x") or name.ends_with(".y"):   # of a const point
		entry = find_name(name.left(-2))
		if entry.get("k") == "value" and entry.v.t == "Point":
			return { "t": "Length", "x": entry.v[name.right(1)], "c": true }
	if name.ends_with(".length"):
		entry = find_name(name.trim_suffix(".length").trim_prefix("this."))
		if entry.get("k") == "array":
			if not can_use(entry, name, node.line):
				return bad()
			return { "t": "int", "c": false, "x": "list_size(%d)" % entry.number if entry.holds == 0 else "list_alive(%d, %d)" % [entry.number, entry.holds] }
		if entry.get("k") == "list":
			return { "t": "int", "x": str(entry.items.size()), "c": true }
	var bullet := bullet_before_dot(name)
	if bullet.get("which", 0) == 1:
		return other_value(bullet, node.line)
	var other := enemy_before_dot(name, node.line)
	var task := task_before_dot(name)
	if not task.is_empty():
		if name.ends_with(".is_running"):
			return { "t": "int", "x": "task_running(%s)" % task.x, "c": false }
		return bad(node.line, "a Task has is_running and stop()")
	var laser := laser_before_dot(name)
	if not laser.is_empty():
		return laser_value(laser, node.line)
	if not other.is_empty():
		return enemy_value(other, name.get_slice(".", name.get_slice_count(".") - 1), node.line)
	var rule := value_rule(name)
	if not rule.is_empty():
		var value := library_value(rule, name in ["true", "false", "null"])
		if name == "this.hp" and unit.has("bottom"):
			value.x = join("-", value.x, unit.bottom)   # in an attack: its own HP
		return value
	if classes.has(name):
		if classes[name].kind == "Bullet":
			touched[name] = node.line
			return { "t": "class", "x": str(groups.get(name, 0)), "c": true }
		return bad(node.line, "%s is a class: it can't be used as a value%s" % [name, ", but %s() is a curve" % name if classes[name].kind == "Curve" else ""])
	var prefix := name.get_slice(".", 0)
	var constant := name.substr(prefix.length() + 1)
	if prefix == "Sprite" and side != Side.ENEMY:
		if not sprites.is_empty() and not constant in sprites:
			return bad(node.line, "the character has no sprite %s%s (it has %s)" % [constant, did_you_mean(constant, sprites), ", ".join(sprites)])
		return { "t": "Sprite", "x": constant, "c": true }
	if StgLibrary.NAMES.has(prefix) and name.contains("."):
		rule = StgLibrary.NAMES[prefix]
		var known := names_of(prefix)
		if not constant in known:
			var hint := did_you_mean(constant, known)
			if known.is_empty():
				hint = ": add it in assets/assets.json"
			return bad(node.line, "%s has no %s%s" % [prefix, constant, hint if hint != "" else " (it has %s)" % ", ".join(known)])
		var ecl: String = rule[1].get(constant, constant)
		# ECL knows its own names; the others are numbers
		var value := ecl if rule[0] in ECLParser.NAME_TABLES else str(rule[0][ecl])
		return { "t": rule[2] if rule.size() > 2 else prefix, "x": value, "c": true }
	if enums.has(prefix):
		var values: Array = enums[prefix].values
		if not constant in values:
			if constant == "":
				return bad(node.line, "%s is an enum: use one of its values, like %s.%s" % [prefix, prefix, values[0]])
			var hint := did_you_mean(constant, values)
			return bad(node.line, "%s has no %s%s" % [prefix, constant, hint if hint != "" else " (it has %s)" % ", ".join(values)])
		return { "t": prefix, "x": str(values.find(constant)), "c": true }
	if StgLibrary.VALUES.has(name) or StgLibrary.BULLET_VALUES.has(name):
		return bad(node.line, "%s %s" % [name, "doesn't exist for a bullet" if in_event else ("only exists in a bullet's on_burst" if side == Side.ENEMY else "can't be read by a shot or a bomb")])
	if StgLibrary.PLAYER_VALUES.has(name):
		return bad(node.line, "%s is for shot types and bombs" % name)
	if not called_method(name).is_empty():
		return bad(node.line, "%s is a method: call it with %s(...), or run it at the same time with start(%s)" % [name, name, name])
	for table in enums:
		if name in enums[table].values:
			return bad(node.line, "unknown name %s - did you mean %s.%s?" % [name, table, name])
	for table in StgLibrary.NAMES:
		if name in names_of(table):
			return bad(node.line, "unknown name %s - did you mean %s.%s?" % [name, table, name])
	return bad(node.line, "unknown name %s%s" % [name, did_you_mean(name, names_in_scope() + StgLibrary.VALUES.keys())])

# The Task kept in a variable before the dot: spiral in spiral.stop. {} if none
func task_before_dot(path: String) -> Dictionary:
	var entry := find_name(path.left(maxi(path.rfind("."), 0)))
	if entry.get("k") != "var" or entry.type != "Task" or (entry.routine != -1 and entry.routine != routine):
		return {}
	return { "t": "Task", "x": "$%d" % entry.slot, "c": false }

# The Laser kept in a variable before the dot, and what comes after it
# (member): beam in beam.turn, beam.tip.x. {} if none
func laser_before_dot(path: String) -> Dictionary:
	var dot := path.rfind(".")
	if path.ends_with(".tip.x") or path.ends_with(".tip.y"):
		dot = path.length() - 6
	var entry := find_name(path.left(maxi(dot, 0)))
	if entry.get("k") != "var" or entry.type != "Laser" or (entry.routine != -1 and entry.routine != routine):
		return {}
	return { "x": "$%d" % entry.slot, "member": path.substr(dot + 1) }

# beam.angle, beam.tip
func laser_value(laser: Dictionary, line: int) -> Dictionary:
	var name: String = laser.member.get_slice(".", 0)
	if not StgLibrary.LASER_VALUES.has(name):
		return bad(line, "a Laser has no .%s%s (it has: %s)" % [name, did_you_mean(name, StgLibrary.LASER_VALUES.keys()), ", ".join(StgLibrary.LASER_VALUES.keys())])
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
	if dot == -1 or side != Side.ENEMY:
		return {}
	var before := path.left(dot)
	if before.begins_with(StgLibrary.TEAM_BOSS) and not before.contains("."):
		return team_boss(before, line)
	var entry := find_name(before)
	if entry.get("k") == "var" and is_enemy(entry.type):
		return eval_name({ "path": before, "line": line })
	if before == "stage" and entry.is_empty():
		return the_stage(path.substr(dot + 1), line)
	var other := enemy_before_dot(before, line)
	if other.is_empty() or other.t == "?":
		return other
	var v := enemy_value(other, before.get_slice(".", before.get_slice_count(".") - 1), line)
	return v if is_enemy(v.t) else {}

# The stage being played, like an enemy kept in a variable: its fields are
# shared by everyone (stage.keys_found). With several stages, the one that has
# this field
func the_stage(member: String, line: int) -> Dictionary:
	var cls := main_class(["Stage"])
	var slot := -1
	for c in classes:
		if classes[c].kind != "Stage":
			continue
		var name: String = visibility.find(c, member, "fields", line).get("name", "")
		for f in unit_of(c).fields:
			if f.name != name:
				continue
			if slot != -1 and f.slot != slot:
				return bad(line, "several stages have a field %s: put it in one class that they all extend" % member)
			if slot == -1:
				slot = f.slot
				cls = c
	if cls == "":
		err(line, "there's no stage in this script: This.stage.something is a field of its class that extends Stage")
		return { "t": "?", "x": "0", "c": false }
	return { "t": "Enemy:" + cls, "x": "$STAGE", "c": false }

# A field of an enemy kept in a variable: { type, slot }, {} if there's none
# that this line can use
func enemy_field(other: Dictionary, name: String, line: int) -> Dictionary:
	if other.t.contains(":"):
		var cls: String = other.t.get_slice(":", 1)
		var member := visibility.find(cls, name, "fields", line)
		if member.get("hidden", "") != "":
			return {}
		for f in unit_of(cls).fields:
			if f.name == member.get("name"):
				return f
	return {}

# Why this line can't use a member of an enemy kept in a variable, "" if it
# can or if there's none
func hidden_member(other: Dictionary, name: String, line: int) -> String:
	if not other.t.contains(":"):
		return ""
	return visibility.find(other.t.get_slice(":", 1), name, "fields", line).get("hidden", "")

# The fields of a class that this line can give: Guardian(anger=3), by the
# name the script says
func given_fields(cls: String, line: int) -> Dictionary:
	var list := {}
	for f in class_fields(cls):
		if visibility.refusal(f, line) == "":
			list[StgVisibility.plain_name(f.name)] = f
	return list

# The arguments of Guardian(anger=3), without the fields this line can't use
func open_args(cls: String, args: Array, line: int) -> Array:
	return args.filter(func(a):
		var why: String = visibility.find(cls, a.name.get_slice(".", 0), "fields", line).get("hidden", "") if a.name != "" else ""
		if why != "":
			err(line, why)
		return why == "")

# What can be read from it: left.hp, and its class's fields
func enemy_value(other: Dictionary, name: String, line: int) -> Dictionary:
	if other.t == "?":
		return bad()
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
		return bad()
	var why := hidden_member(other, name, line)
	if why != "":
		return bad(line, why)
	var known := StgLibrary.ENEMY_VALUES.keys()
	if other.t.contains(":"):
		known += unit_of(other.t.get_slice(":", 1)).fields.map(func(f): return f.name)
	var hint := "" if other.t.contains(":") else ". For the fields of its class, say which one it is: Puppet left = ..."
	return bad(line, "an enemy has no .%s%s (it has: %s)%s" % [name, did_you_mean(name, known), ", ".join(known), hint])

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
	if side != Side.ENEMY and (name in StgLibrary.ENEMY_MATH or name == "random_from"):
		return bad(line, "%s() isn't for shot types and bombs" % name)
	match name:
		"Bezier":
			if node.args.size() != 4 or node.args.any(func(a): return a.name != ""):
				return bad(line, "a Bezier takes 4 points: Bezier(start, pull, pull, end)")
			return { "t": "Bezier", "x": "0", "c": true, "points": node.args.map(func(a): return a.value), "scope": scope }
		"offset":
			var p := bind("Angle angle, Length distance", node.args, line, name)
			return { "t": "Point", "x": "cos(%s, %s)" % [p.angle, p.distance], "y": "sin(%s, %s)" % [p.angle, p.distance], "c": false }
		"angle_to", "distance_to":
			var nodes := bind_nodes("Point target", node.args, line, name)
			if not nodes.has("target"):
				return bad(line, "%s needs a point, like %s(Player)" % [name, name])
			var v := eval_as("Point", nodes.target)
			need("Point", v, line, name)
			if v.t != "Point":
				return bad()
			var is_angle := name == "angle_to"
			return { "t": "Angle" if is_angle else "Length", "x": "%s(%s - $X, %s - $Y)" % ["angle" if is_angle else "dist", v.x, v.y], "c": false }
		"random_from":
			return eval_random_from(node)
		"get_kept_value":
			var values := bind("text name, int start=0", node.args, line, name)
			return { "t": "int", "x": "kept(%d, %s)" % [values.name.hash() & 0x3FFFFFFF, values.start], "c": false }
		"level_point":
			var v := eval_as("Point", bind_nodes("Point at", node.args, line, name).get("at", { "n": "bad", "line": line }))
			need("Point", v, line, "at")
			return { "t": "Point", "x": join("-", v.x, "$CAMX"), "y": join("-", v.get("y", "0"), "$CAMY"), "c": false }
		"find_nearest":
			var nodes := bind_nodes("class who, Point to", node.args, line, name)
			var to := { "t": "Point", "x": "$X", "y": "$Y" }
			if nodes.has("to"):
				to = eval_as("Point", nodes.to)
				need("Point", to, line, "to")
			var cls := searched_class(node)
			return { "t": "Enemy" if cls in ["", "Enemy"] else enemy_type(cls), "c": false,
					"x": "nearest_enemy(%d, %s, %s)" % [searched.get(cls, 0), to.x, to.get("y", "0")] }
		"count_enemies":
			return { "t": "int", "x": "count_enemies(%d)" % searched.get(searched_class(node), 0), "c": false }
		"count_bullets":
			var nodes := bind_nodes("Point at, Length radius", node.args, line, name)
			if not nodes.has("at") or not nodes.has("radius"):
				return bad(line, "count_bullets needs a place and a size: count_bullets(at=Player, radius=60px)")
			var at := eval_as("Point", nodes.at)
			var radius := eval(nodes.radius)
			need("Point", at, line, "at")
			need("Length", radius, line, "radius")
			return { "t": "int", "x": "count_bullets(%s, %s, %s)" % [at.x, at.get("y", "0"), radius.x], "c": false }
		"find_all":
			return bad(line, "find_all goes in a for: for (Enemy one in find_all(Enemy)) { }")
		"start":
			if side == Side.ENEMY and in_method():
				write_start(node)
				var running := new_temp(line)
				emit("%s = $TASK" % running, line)
				return { "t": "Task", "x": running, "c": false }
	if name == "ask" or name.ends_with(".ask"):
		var who := speaker_before_dot(name, line)
		if who != "":
			return eval_question(who, node)
	if StgLibrary.MATH.has(name):
		return eval_math(node)
	var fired_by := name.get_slice(".", 0)
	if side == Side.ENEMY and name.contains(".") and classes.has(fired_by) and classes[fired_by].kind == "Bullet":
		var shot := name.substr(fired_by.length() + 1)
		if not shot in StgLibrary.LASERS:
			return bad(line, "only a laser can be kept in a variable (%s): for bullets, fire them into a Group" % ", ".join(StgLibrary.LASERS))
		if not in_method():
			return bad(line, "a laser can only be fired in a method")
		write_shot(fired_by, shot, node)
		var laser := new_temp(line)
		emit("%s = $LASER" % laser, line)
		return { "t": "Laser", "x": laser, "c": false }
	if classes.has(name) and classes[name].kind == "Curve":
		return { "t": "Curve", "x": "0", "c": true, "cls": name, "args": node.args, "scope": scope }
	if classes.has(name):
		return bad(line, "%s is a class: it can't be used as a value%s" % [name, ", but summon(%s, at=...) is one" % name if classes[name].kind in StgLibrary.THINGS else ""])
	if side == Side.ENEMY and name in ["spawn", "summon"]:
		if not in_method():
			return bad(line, "%s() only works in a method" % name)
		var type := write_spawn(node)
		var who := new_temp(line)
		emit("%s = $NEW" % who, line)
		return { "t": type, "x": who, "c": false }
	var found := called_method(name)
	if not found.is_empty() and found[1].type != "void":
		return eval_method(found, node)
	if not found.is_empty() or is_built_in(name) or not enemy_before_dot(name, line).is_empty():
		return bad(line, "%s() doesn't give back a value" % name)
	return bad(line, "unknown function %s()%s" % [name, did_you_mean(name, StgLibrary.MATH.keys() + SPECIAL_MATH)])

# The class find_nearest(Fairy), find_all(Fairy) or count_enemies(Fairy) looks for
func searched_class(node: Dictionary) -> String:
	var cls: String = node.args[0].value.get("path", "") if not node.args.is_empty() else ""
	if cls == "Enemy":
		return cls
	if not interfaces.has(cls) and (not classes.has(cls) or not classes[cls].kind in StgLibrary.THINGS + ["Boss"]):
		err(node.line, "%s looks for a class that extends Enemy or Boss, an interface, or Enemy for all of them%s" % [node.path, did_you_mean(cls, classes.keys() + interfaces.keys())])
		return ""
	if searched[cls] >= 1 << MAX_KINDS:
		err(node.line, "too many classes are looked for: %d at most" % MAX_KINDS)
	return cls

# random_from(rainbow): one value of a list
func eval_random_from(node: Dictionary) -> Dictionary:
	var line: int = node.line
	var path: String = node.args[0].value.get("path", "") if node.args.size() == 1 else ""
	var list := find_name(path.trim_prefix("this."))
	if list.get("k") == "array":
		if not can_use(list, path, line):
			return bad()
		var which := "rand(0, max(list_size(%d) - 1, 0))" % list.number
		if list.type == "Point":
			if not in_method():
				return bad(line, "a random point can only be chosen in a method")
			var kept := new_temp(line)
			emit("%s = %s" % [kept, which], line)
			which = kept
		return array_item(list, which)
	if list.get("k") != "list":
		return bad(line, "random_from needs a list, like random_from(rainbow)")
	var number := "rand(0, %d)" % (list.items.size() - 1)
	if list.type == "Point":   # rolled once for its x and y
		if not in_method():
			return bad(line, "a random point can only be chosen in a method")
		var rolled := new_temp(line)
		emit("%s = %s" % [rolled, number], line)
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
		return bad(line, "%s() can only be called in a method" % node.path)
	var values := []
	if side == Side.ENEMY:
		var args := method_args(node.path, found, node.args, line)
		emit(method_call(method_label(unit, found[0], found[1].name, in_event), args), line)
		style_now = ""
	for name in (["$RES", "$RES2"] if type == "Point" else ["$RES"]):
		values.append(new_temp(line))
		if side == Side.ENEMY:
			emit("%s = %s" % [values[-1], name], line)
	if side != Side.ENEMY:
		write_inline(found, found[1].name, node, values)
	var v := { "t": type, "x": values[0], "c": false }
	if type == "Point":
		v["y"] = values[1]
	return v

# Test for code that runs, where instructions can be written (not the settings
# of a class or its constants)
func in_method() -> bool:
	var s = scope
	while s != null and not unit.is_empty():
		if is_same(s, unit.scope) or is_same(s, unit.function_scope):
			return true
		s = s.up
	return false

# A function of StgLibrary.MATH
func eval_math(node: Dictionary) -> Dictionary:
	var name: String = node.path
	var line: int = node.line
	var rule: Array = StgLibrary.MATH[name]
	var params := StgLibrary.signature(rule[0])
	var given := bind_nodes(rule[0], node.args, line, name)
	var type := ""   # what T is here: the first value that isn't a plain 0
	var constant := not name in ["random", "random_angle", "choose_by_difficulty"]
	var all := {}
	var values := {}
	for p in params:
		if not given.has(p.name):
			return bad(line, "%s needs %s" % [name, p.name])
		all[p.name] = eval(given[p.name])
		if p.type == "T" and type == "" and not all[p.name].get("zero", false):
			type = all[p.name].t
	if type == "":
		type = "int"
	if type in OBJECT_TYPES or is_enemy(type) or type in ["Point", "text", "place", "class", "Sprite", "null", "Task", "Laser", "Text"]:
		return bad(line, "%s works with numbers, not with a %s" % [name, type])
	for p in params:
		need(type if p.type == "T" else p.type, all[p.name], line, p.name)
		values[p.name] = all[p.name].x
		constant = constant and all[p.name].c
	return { "t": type if rule[1] == "T" else rule[1], "x": rule[2].format(values), "c": constant }

# A condition: an int (0 = false)
func condition(node: Dictionary) -> Dictionary:
	var v := eval(node)
	if is_enemy(v.t):
		err(node.get("line", 0), "a condition needs a yes or no: is_alive, or != null")
	elif v.t != "int" and v.t != "?":
		err(node.get("line", 0), "a condition compares things: write x > 0px, not just x")
	return v

# test ? a : b
func choose(test: Dictionary, a: Dictionary, b: Dictionary, line: int) -> Dictionary:
	var type: String = b.t if a.get("zero", false) else a.t
	if not fits(type, a) or not fits(type, b):
		return bad(line, "both choices of ? : must be the same kind of value")
	if type == "text" or b.t == "text":
		a = as_text_number(a)
		b = as_text_number(b)
		type = "Text"
	if type in OBJECT_TYPES:
		return bad(line, "? : can't choose a %s: use if" % type)
	var v := { "t": type, "x": "pick(%s, %s, %s)" % [test.x, a.x, b.x], "c": test.c and a.c and b.c }
	if type == "Point":
		if is_random(test.x):   # it would be rolled twice, once for x and once for y
			return bad(line, "put the random number in a variable first, then choose the point")
		v["y"] = "pick(%s, %s, %s)" % [test.x, a.y, b.y]
	return v

# Both sides of an operator
func binary(op: String, a: Dictionary, b: Dictionary, line: int) -> Dictionary:
	if a.t == "?" or b.t == "?":
		return bad()
	if op in ["==", "!="]:
		a = as_text_number(a)
		b = as_text_number(b)
	var constant: bool = a.c and b.c
	if op in ["&&", "||"]:
		need("int", a, line, op)
		need("int", b, line, op)
		return { "t": "int", "x": join(op, a.x, b.x), "c": constant }
	if is_enemy(a.t) and b.t == "Point":
		a = place_of(a)
	elif is_enemy(b.t) and a.t == "Point":
		b = place_of(b)
	if (is_enemy(a.t) or is_enemy(b.t)) and op in ["<", "<=", ">", ">="]:
		return bad(line, "enemies can only be compared with == and !=")
	if (a.t in ["Task", "Laser", "Text"] or b.t in ["Task", "Laser", "Text"]) and op in ["<", "<=", ">", ">="]:
		return bad(line, "a %s can only be compared with == and !=" % (a.t if a.t in ["Task", "Laser", "Text"] else b.t))
	if op in ["==", "!=", "<", "<=", ">", ">="]:
		if not (fits(a.t, b) or fits(b.t, a)) or a.t in OBJECT_TYPES or a.t in ["Point", "text", "place", "class", "Sprite"]:
			return bad(line, "can't compare %s with %s" % [wanted_text(a.t).get_slice(",", 0), wanted_text(b.t).get_slice(",", 0)])
		return { "t": "int", "x": join(op, a.x, b.x), "c": constant }
	if a.t == "Point" and b.t == "Point" and op in ["+", "-"]:
		return { "t": "Point", "x": join(op, a.x, b.x), "y": join(op, a.y, b.y), "c": constant }

	# Player + (6px, -16px), option - (0px, 4px)
	if a.t == "place" and b.t == "Point" and op in ["+", "-"]:
		return { "t": "place", "base": a.base, "x": join(op, a.x, b.x), "y": join(op, a.y, b.y), "c": constant }

	var type := ""
	if a.t in StgLibrary.VALUE_TYPES and b.t in StgLibrary.VALUE_TYPES:
		if op in ["/", "%"] and b.x == "0":
			return bad(line, "division by zero")
		match op:
			"+", "-":
				if fits(a.t, b):
					type = a.t
				elif fits(b.t, a):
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
		return bad(line, "can't %s %s and %s" % [OP_WORDS[op], wanted_text(a.t).get_slice(",", 0), wanted_text(b.t).get_slice(",", 0)])
	return { "t": type, "x": join(op, a.x, b.x), "c": constant }

# "a op b" in ECL, computed now if both are numbers
static func join(op: String, a: String, b: String) -> String:
	if a.is_valid_int() and b.is_valid_int():
		return str(ECLParser.apply_binary(ECLParser.BINARY_OPS[op][1], a.to_int(), b.to_int()))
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
		changed_lists[tokens[at].t] = true
		return
	var depth := 0
	for k in range(at + 1, tokens.size() - 1):
		if tokens[k].t == "[" and tokens[k].k == "op":
			depth += 1
		elif tokens[k].t == "]" and tokens[k].k == "op":
			depth -= 1
			if depth == 0:
				if tokens[k + 1].k == "op" and tokens[k + 1].t in StgParser.ASSIGNS + ["++", "--"]:
					changed_lists[tokens[at].t] = true
				return

# Test for a list that starts empty, or that the script changes
func is_changing_list(node: Dictionary) -> bool:
	return node.n == "var" and node.list and node.value.get("n") == "list" and (node.value.items.is_empty() or changed_lists.has(StgVisibility.plain_name(node.name)))

# A list that can change: its entry in a scope. Numbers from THREAD_LISTS on
# are shared by the tasks of the enemy (the fields). A list of points is two
# lists, for x and y
func make_array(node: Dictionary, shared: bool, is_field := false) -> Dictionary:
	check_name(node.name, node.line)
	if side != Side.ENEMY:
		err(node.line, "a list that changes isn't for shot types and bombs")
	var type: String = "Point" if node.type == "Point" else var_type(node.type, node.line)
	var number := list_count
	list_count += 2 if type == "Point" else 1
	if list_count > EnemyState.THREAD_LISTS:
		err(node.line, "too many lists that change in this script: %d at most (a list of points counts for two)" % EnemyState.THREAD_LISTS)
	var holds := EnemyState.Holds.NUMBERS
	if is_enemy(type):
		holds = EnemyState.Holds.ENEMIES
	elif type == "Laser":
		holds = EnemyState.Holds.LASERS
	elif type == "Task":
		holds = EnemyState.Holds.TASKS
	return { "k": "array", "type": type, "number": number + (EnemyState.THREAD_LISTS if shared else 0), "holds": holds,
			"routine": -1 if is_field else routine }

# Writes its first values
func fill_array(list: Dictionary, node: Dictionary) -> void:
	emit("ARC %d" % list.number, node.line)
	if list.type == "Point":
		emit("ARC %d" % (list.number + 1), node.line)
	for item in node.value.items:
		add_to_array(list, eval_as(list.type, item), node.line, node.name)

func add_to_array(list: Dictionary, v: Dictionary, line: int, what: String) -> void:
	need(list.type, v, line, what)
	emit("ARA %d %s" % [list.number, v.x], line)
	if list.type == "Point":
		emit("ARA %d %s" % [list.number + 1, v.get("y", "0")], line)

# The list with that name (this.name too): {} if it isn't one
func find_list_entry(name: String) -> Dictionary:
	var entry := find_name(name.trim_prefix("this."))
	return entry if entry.get("k") in ["list", "array"] else {}

# Test for a list that this task can use
func can_use(list: Dictionary, name: String, line: int) -> bool:
	if list.routine != -1 and list.routine != routine:
		err(line, other_routine_message(name))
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
	need("int", index, node.line, "the number of a value of " + node.path)
	if not can_use(list, node.path, node.line):
		return bad()
	if list.type == "Point" and is_random(index.x) and node.member == "":
		return bad(node.line, "put the random number in a variable first, then read the list")
	var v := array_item(list, index.x)
	if node.member == "":
		return v
	if is_enemy(list.type):
		return enemy_value(v, node.member, node.line)
	if list.type != "Point" or not node.member in ["x", "y"]:
		return bad(node.line, "a value of %s has no .%s" % [node.path, node.member])
	return { "t": "Length", "x": v[node.member], "c": false }

# spots[i] = value, spots[i] += value
func write_set_item(node: Dictionary) -> void:
	var list := find_list_entry(node.path)
	if list.get("k") != "array":
		err(node.line, "%s is const: its values can't change" % node.path if not list.is_empty() else "%s isn't a list" % node.path)
		return
	if not can_use(list, node.path, node.line):
		return
	var index := eval(node.index)
	need("int", index, node.line, "the number of a value of " + node.path)
	if is_random(index.x):
		err(node.line, "put the random number in a variable first, then change the list")
	var v := eval_as(list.type, node.value)
	if node.op != "=":
		v = binary(node.op[0], array_item(list, index.x), v, node.line)
	need(list.type, v, node.line, node.path)
	emit("ARS %d %s %s" % [list.number, index.x, v.x], node.line)
	if list.type == "Point":
		emit("ARS %d %s %s" % [list.number + 1, index.x, v.get("y", "0")], node.line)

# spots.add(value), spots.clear()...
func write_list_call(node: Dictionary) -> void:
	var line: int = node.line
	var name: String = node.path.left(node.path.rfind("."))
	var method: String = node.path.substr(name.length() + 1)
	var list := find_list_entry(name)
	if not StgLibrary.LIST_METHODS.has(method):
		err(line, "a list has no %s()%s (it has: %s)" % [method, did_you_mean(method, StgLibrary.LIST_METHODS.keys()), ", ".join(StgLibrary.LIST_METHODS.keys())])
		return
	if list.k == "list":
		err(line, "%s is const: its values can't change" % name)
		return
	if not can_use(list, name, line):
		return
	var rule: Array = StgLibrary.LIST_METHODS[method]
	var nodes := bind_nodes(rule[0], node.args, line, node.path)
	if method == "add":
		if not nodes.has("value"):
			err(line, "%s needs a value: %s" % [node.path, wanted_text(list.type)])
			return
		add_to_array(list, eval_as(list.type, nodes.value), line, node.path)
		return
	if method == "remove" and list.type == "Point":
		err(line, "a point is removed by its number: %s.remove_at(0)" % name)
		return
	var values := bind(rule[0].replace("T ", list.type + " "), node.args, line, node.path)
	for number in ([list.number, list.number + 1] if list.type == "Point" else [list.number]):
		values["list"] = str(number)
		emit(rule[1].format(values), line)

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
			err(line, "%s needs %s" % [node.path, needed])
			return
	scope = { "names": {}, "up": scope }
	# Read once, before the loop
	var amount := keep_value(node.path, "amount", "int", given.amount, line)
	var number := "$%d" % declare_local("(number)", "int", line)
	var place := {}
	if is_row:
		var from := eval_as("Point", given.from)
		need("Point", from, line, "from")
		from = keep_point(from, "(from)", line)
		var to := eval_as("Point", given.to)
		need("Point", to, line, "to")
		to = keep_point(to, "(to)", line)
		for axis in ["x", "y"]:
			place[axis] = "(%s + (%s - %s) * %s / max(%s - 1, 1))" % [from[axis], to[axis], from[axis], number, amount]
	else:
		var center := { "x": "$SELFX", "y": "$SELFY" }
		if given.has("at"):
			center = eval_as("Point", given.at)
			need("Point", center, line, "at")
			center = keep_point(center, "(at)", line)
		var radius := keep_value(node.path, "radius", "Length", given.radius, line)
		var start := keep_value(node.path, "start_angle", "Angle", given.start_angle, line) if given.has("start_angle") else "0"
		var turn := "%s + %s * %d / max(%s, 1)" % [start, number, GameBoard.ANGLE_UNIT, amount]
		place = { "x": "(%s + cos(%s, %s))" % [center.x, turn, radius], "y": "(%s + sin(%s, %s))" % [center.get("y", "0"), turn, radius] }
	var at := { "n": "ecl", "v": { "t": "Point", "x": place.x, "y": place.y, "c": false }, "line": line }
	var body := [{ "n": "call", "path": verb, "args": [{ "name": "", "value": given.who }, { "name": "at", "value": at }], "line": line }]
	if given.has("into"):
		var list := find_list_entry(given.into.get("path", ""))
		if list.get("k") != "array" or not is_enemy(list.type):
			err(line, "into needs a list of enemies, like Fairy[] fairies;")
		else:
			var new := { "n": "ecl", "v": { "t": enemy_type(given.who.get("path", "")), "x": "$NEW", "c": false }, "line": line }
			body.append({ "n": "call", "path": given.into.path + ".add", "args": [{ "name": "", "value": new }], "line": line })
	var i := { "n": "name", "path": "(number)", "line": line }
	var how_many := { "n": "ecl", "v": { "t": "int", "x": amount, "c": false }, "line": line }
	if given.has("every"):   # between two of them
		var more := { "n": "binary", "op": "<", "line": line, "b": how_many, "a": { "n": "ecl", "v": { "t": "int", "x": "(%s + 1)" % number, "c": false }, "line": line } }
		body.append({ "n": "if", "test": more, "other": [], "line": line, "body": [{ "n": "call", "path": "wait", "args": [{ "name": "", "value": given.every }], "line": line }] })
	emit("%s = 0" % number, line)
	write_loop({ "n": "for", "line": line, "first": {}, "body": body,
		"test": { "n": "binary", "op": "<", "a": i, "b": how_many, "line": line },
		"step": { "n": "assign", "path": "(number)", "op": "+=", "value": { "n": "one", "line": line }, "line": line } })
	close_scope()

# An argument read once: a constant as it is, or in a variable
func keep_value(what: String, name: String, type: String, node: Dictionary, line: int) -> String:
	var v := eval(node)
	need(type, v, line, "%s of %s" % [name, what])
	return keep_ecl(v.x, v.c, type, "(%s)" % name, line)

func keep_point(v: Dictionary, name: String, line: int) -> Dictionary:
	return { "x": keep_ecl(v.x, v.c, "Length", name + ".x", line), "y": keep_ecl(v.get("y", "0"), v.c, "Length", name + ".y", line) }

func keep_ecl(x: String, constant: bool, type: String, name: String, line: int) -> String:
	if constant:
		return x
	var slot := declare_local(name, type, line)
	emit("$%d = %s" % [slot, x], line)
	return "$%d" % slot

# move_along(Rose(), 2s), in a bullet's main
func follow_ecl(node: Dictionary) -> String:
	var line: int = node.line
	var given := bind_nodes(StgLibrary.STEPS.move_along[0], node.args, line, "move_along")
	if not given.has("curve") or not given.has("time"):
		err(line, "move_along needs a curve and a time, like move_along(Rose(), 2s)")
		return "BRS"
	var curve := eval(given.curve)
	need("Curve", curve, line, "curve")
	var time := eval(given.time)
	need("Frames", time, line, "time")
	if curve.t == "Bezier":
		return "BFZ %s %s" % [time.x, curve_ecl(curve, false, line)]
	return "BFL %s %s" % [time.x, shape_ecl(curve, line).trim_prefix("CRV ")] if curve.t == "Curve" else "BRS"
