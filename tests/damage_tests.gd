extends "res://tests/test_group.gd"
# Scripts nobody would write:
#   damaged   real scripts with words removed, doubled, swapped, replaced, or
#             cut in the middle, from a seed. Either the compiler says what's
#             wrong, on a line that exists, or what it made plays
#   absurd    every instruction with numbers that make no sense
# Never an error of GDScript itself.
#
#   --seeds 5000 --first-seed 1234   which damages (random_tests.gd)
#   --trace                          says each one before trying it: the last one
#                                    said is the one that hangs

const CodeCheck := preload("res://tests/code_check.gd")
const FOLDERS := ["res://ecl/cards", "res://ecl/stages", "res://tests/stages", "res://tests/stg", "res://tests/cards", "res://character/reimu", "res://character/marisa"]
const SEEDS := 300             # without --seeds
const PLAYED := 60             # frames

# Listens to everything that goes wrong
class Listener extends Logger:
	var mutex := Mutex.new()
	var ours := PackedStringArray()       # push_error: the engine's answers
	var internal := PackedStringArray()   # GDScript's and Godot's own errors

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, traces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		mutex.lock()
		if function == "push_error":
			ours.append(rationale if rationale != "" else code)
		else:
			var where := "%s:%d" % [file, line]
			for trace in traces:
				if trace.get_frame_count() > 0:
					where = "%s:%d" % [trace.get_frame_file(0), trace.get_frame_line(0)]
			internal.append("%s (%s)" % [rationale if rationale != "" else code, where])
		mutex.unlock()

	func forget() -> void:
		ours.clear()
		internal.clear()

var listener := Listener.new()
var is_traced := "--trace" in OS.get_cmdline_user_args()

func trace(what: String) -> void:
	if is_traced:
		printerr("trying ", what)

# ---------------------------------------------------------------------------
# damaged
# ---------------------------------------------------------------------------

# Words, numbers, texts, comments, spaces and signs
var pieces := RegEx.create_from_string("[A-Za-z_]\\w*|\\d+(\\.\\d+)?|\"[^\"\\n]*\"|//[^\\n]*|\\s+|.")

# What a script gets instead of one of its words, when it's not another one of its own
const STRANGERS := ["class", "enum", "struct", "void", "if", "else", "for", "while", "repeat", "forever", "switch", "case", "return",
	"this", "This", "super", "abstract", "interface", "is", "nobody", "true", "0", "-1", "999999999999", "0.0001", "1e9", "\"", "'", "/*", "//",
	"(", ")", "{", "}", "[", "]", ";", ",", ".", "=", "==", "&&", "%", "/", "px", "deg", "s", "\n", "\t", "é", "$", "@", "#", "\\"]

const NUMBERS := ["0", "1", "2", "-1", "0.5", "7", "64", "1000", "99999", "2147483647", "4294967296"]

# Changes a text without breaking its shape, most of the time: a word for one of
# the same sort, or a line less. It goes further in the compiler than damage()
func disturb(text: String, rng: RandomNumberGenerator) -> String:
	var words := []
	for m in pieces.search_all(text):
		words.append(m.get_string())
	var sorts := { "name": [], "number": [], "text": [], "sign": [] }
	for k in words.size():
		var c: String = words[k][0]
		if c == "\"" and words[k].length() > 1:
			sorts.text.append(k)
		elif StgParser.is_digit(c):
			sorts.number.append(k)
		elif StgParser.is_letter(c):
			sorts.name.append(k)
		elif words[k] in ["+", "-", "*", "/", "%", "<", ">"]:
			sorts.sign.append(k)
	for n in rng.randi() % 2 + 1:
		if rng.randi() % 5 == 0:
			var lines := "".join(words).split("\n")
			lines[rng.randi() % lines.size()] = ""
			return "\n".join(lines)
		var sort: String = ["name", "name", "name", "number", "number", "text", "sign"][rng.randi() % 7]
		if sorts[sort].is_empty():
			continue
		var a: int = sorts[sort][rng.randi() % sorts[sort].size()]
		words[a] = NUMBERS[rng.randi() % NUMBERS.size()] if sort == "number" else words[sorts[sort][rng.randi() % sorts[sort].size()]]
	return "".join(words)

# Breaks a text a few times
func damage(text: String, rng: RandomNumberGenerator) -> String:
	var words := []
	for m in pieces.search_all(text):
		words.append(m.get_string())
	var real := range(words.size()).filter(func(k): return words[k].strip_edges() != "" and not words[k].begins_with("//"))
	for k in rng.randi() % 3 + 1:
		var a: int = real[rng.randi() % real.size()]
		var b: int = real[rng.randi() % real.size()]
		match rng.randi() % 14:
			0, 1, 2: words[a] = ""
			3, 4: words[a] = words[a] + " " + words[a]
			5, 6:
				var kept: String = words[a]
				words[a] = words[b]
				words[b] = kept
			7, 8, 9: words[a] = words[b]
			10, 11: words[a] = STRANGERS[rng.randi() % STRANGERS.size()]
			12:   # a few lines gone
				for w in range(a, mini(a + 40, words.size())):
					words[w] = ""
			13:
				if rng.randi() % 3 == 0:   # the end of the file is gone
					words = words.slice(0, a) + [""]
					real = real.filter(func(w): return w < a)
					if real.is_empty():
						break
	return "".join(words)

func test_damaged(_cards: PackedStringArray) -> void:
	var paths := PackedStringArray()
	for folder in FOLDERS:
		for f in DirAccess.get_files_at(folder):
			if ECLParser.is_script_file(f) and not f in ["needle.ir5f", "bolt.ir5f"]:   # (only used by the others)
				paths.append(folder.path_join(f))
	OS.add_logger(listener)
	for path in paths:   # as they're written, they all play
		listener.forget()
		var answer := try_script(path, FileAccess.get_file_as_string(path))
		if answer != "played" or listener.internal.size() + listener.ours.size() > 0:
			fail("damaged: %s, undamaged: %s %s" % [path, answer, (listener.internal + listener.ours).slice(0, 2)])
	var first: int = runner.number_after("--first-seed", 1)
	var refused := 0
	var played := 0
	var wrong := 0
	var count: int = runner.number_after("--seeds", frames(SEEDS))
	for s in range(first, first + count):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var path := paths[rng.randi() % paths.size()]
		trace("seed %d: %s" % [s, path])
		listener.forget()
		var written := FileAccess.get_file_as_string(path)
		var text := damage(written, rng) if s % 4 == 0 else disturb(written, rng)
		var answer := try_script(path, text)
		if listener.internal.size() > 0:
			answer = "internal error: " + listener.internal[0]
		if answer == "refused":
			refused += 1
		elif answer == "played":
			played += 1
		else:
			fail("damaged: seed %d (%s): %s" % [s, path.get_file(), answer])
			if OS.get_cmdline_user_args().has("--show"):
				print(text)
			wrong += 1
			if wrong == 25:
				break
	OS.remove_logger(listener)
	ECLScripts.clear()
	if wrong == 0:
		print("  ok %d damaged scripts from seed %d: %d refused, %d still make sense" % [count, first, refused, played])

# Compiles a text as if it was that file, and plays it. "refused", "played", or what's wrong
func try_script(path: String, text: String) -> String:
	ECLScripts.clear()
	if path.begins_with("res://character"):
		return try_player_script(path, text)
	var id := -1
	var is_stage := path.contains("/stages/")
	if path.get_extension() == "ir5f":
		var compiler := StgCompiler.new()
		if not compiler.compile(path, text):
			return check_messages(path, text)
		if listener.ours.size() > 0:
			return "accepted, but it said " + listener.ours[0]
		id = ECLParser.compile_file(path, compiler.ecl_text(), compiler.source_lines())
		if id == -1 or listener.ours.size() > 0:
			return "the .ir5f step let this through: " + (listener.ours[0] if listener.ours.size() > 0 else "no message")
		var main := compiler.main_class(StgLibrary.ENEMY_SIDE + StgLibrary.PATTERNS)
		is_stage = compiler.classes[main].kind == "Stage"
	else:
		id = ECLParser.compile_file(path, text)
		if id == -1:
			return check_messages(path, text)
	var problem := ""
	for k in ECLScripts.scripts.size():
		problem = CodeCheck.enemy_problems(k)
		if problem != "":
			return "wrong code in %s: %s" % [ECLScripts.script_paths[k], problem]
	problem = play_script(id, is_stage)
	return "played" if problem == "" else problem

# A refusal says why, and where
func check_messages(path: String, text: String) -> String:
	if listener.ours.is_empty():
		return "refused without a message"
	var lines := text.count("\n") + 1
	for message in listener.ours:
		var at := message.find(path + ":")
		if at == -1:
			if message.contains(".ir5f:") or message.contains(".txt:"):
				continue   # in a file it uses
			return "no file in the message: " + message
		var number := message.substr(at + path.length() + 1).get_slice(":", 0)
		if not number.is_valid_int() or number.to_int() < 1 or number.to_int() > lines:
			return "line %s of %d in the message: %s" % [number, lines, message]
	return "refused"

# Plays it alone for some frames. "" or what went wrong
func play_script(id: int, is_stage: bool, how_long := PLAYED) -> String:
	var game: GameState = Scenario.new(12345)
	if is_stage:
		game.enemies.start_stage_script(id * ECLScripts.SCRIPT_SHIFT)
	else:
		game.enemies.set_ecl_script(game.enemies.spawn(Vector2i(192 * 256, 100 * 256), 1000, 0, 32 * 256, 0, true), id)
	var starts := []
	for k in ECLScripts.scripts.size():
		starts.append(CodeCheck.enemy_starts(k))
	for f in how_long:
		game.play_player()
		for message in listener.ours:
			if message.contains("invalid opcode"):   # a value taken for an instruction
				return "frame %d: %s" % [f, message]
		var lost := find_lost_task(game.enemies, starts)
		if lost != "":
			return "frame %d: %s" % [f, lost]
	return ""

# A task that isn't at the start of an instruction: one didn't read all its arguments
func find_lost_task(enemies: EnemyManager, starts: Array) -> String:
	var t := enemies.t_active.find(1)
	while t != -1:
		@warning_ignore("integer_division")
		var enemy := t / EnemyState.MAX_THREADS
		if enemies.is_used[enemy] and not starts[enemies.scripts[enemy]].has(enemies.t_pointer[t]):
			return "task %d of enemy %d is in the middle of an instruction, at %d" % [t % EnemyState.MAX_THREADS, enemy, enemies.t_pointer[t]]
		t = enemies.t_active.find(1, t + 1)
	return ""

# A shot type and its bomb
func try_player_script(path: String, text: String) -> String:
	var compiler := StgCompiler.new()
	var names := { "NEEDLE": 0, "AMULET": 1 }
	var character := Character.load_id("marisa" if "/marisa/" in path else "reimu")
	names.merge(character.sprite_names, true)
	listener.ours.clear()
	var compiled := compiler.compile_player(path, text, names.keys())
	if compiled.is_empty():
		return check_messages(path, text)
	for kind in [PlayerScript.Kind.SHOT, PlayerScript.Kind.BOMB]:
		var ecl: String = compiled.shot if kind == PlayerScript.Kind.SHOT else compiled.bomb
		if ecl == "":
			continue
		var script := PlayerScript.compile(path, ecl, names, kind)
		if script == null or listener.ours.size() > 0:
			return "the .ir5f step let this through: " + (listener.ours[0] if listener.ours.size() > 0 else "no message")
		var problem := CodeCheck.player_problems(script)
		if problem != "":
			return "wrong code: " + problem
		if kind == PlayerScript.Kind.SHOT:
			character.shot_script = script
		else:
			character.bomb_script = script
	var game: GameState = Scenario.new(12345)
	game.player.character = character
	for f in PLAYED:
		game.step(PlayerState.IN_SHOT | (PlayerState.IN_BOMB if f == 20 else 0) | (PlayerState.IN_FOCUS if f % 20 > 10 else 0))
	return "played"

# ---------------------------------------------------------------------------
# absurd
# ---------------------------------------------------------------------------

const ABSURD_SEEDS := 4        # without --seeds: each one has every instruction once
const PER_SCRIPT := 6          # instructions in a script
const ABSURD_FRAMES := 20
const ABSURD := [0, 1, 2, -1, -5, 3, 7, 15, 16, 17, 64, 255, 256, 999, 4096, 65535, 65536, -70000, 1 << 20, 1 << 24, 2147483647, -2147483648]
# They decide where the script goes: written by make_absurd itself
const NOT_ABSURD := ["REP", "END", "RET", "TEN", "SET"]

const CALLS := ["CAL", "CAK", "CRV", "BFL"]

func absurd(rng: RandomNumberGenerator) -> String:
	match rng.randi() % 8:
		0: return str(rng.randi_range(-40, 400))
		1: return "$%d" % rng.randi_range(0, 63)
		2: return "$NEW"
		3: return "($0 * %d - $TIME)" % ABSURD[rng.randi() % ABSURD.size()]
		4:   # any function
			var name: String = ECLExpr.FUNCTIONS.keys()[rng.randi() % ECLExpr.FUNCTIONS.size()]
			var values := range(ECLExpr.FUNCTIONS[name][1]).map(func(_k): return str(ABSURD[rng.randi() % ABSURD.size()]))
			return "%s(%s)" % [name, ", ".join(values)]
	return str(ABSURD[rng.randi() % ABSURD.size()])

# A script that gives some instructions absurd values
func make_absurd(names: Array, rng: RandomNumberGenerator) -> String:
	var lines := PackedStringArray(["EHP 1000", "BST RICE RED", "BGP 1"])
	for name in names:
		var words := PackedStringArray([name])
		var limits: Array = ECLInstructions.ARG_COUNT[name]
		var text: String = ["\"\"", "\"{}\"", "\"boss\"", "\"{0} {9} {\""][rng.randi() % 4]
		var has_text: bool = name in ECLParser.TEXT_AFTER_BAR or name == "PRT"
		var count: int = limits[1] if rng.randi() % 3 > 0 else limits[0]
		for i in count - (1 if has_text else 0):
			if i == ECLInstructions.LABEL_ARG.get(name, -1) or i == ECLInstructions.SCRIPT_ARG.get(name, -1):
				# (what's called comes back with RET, the rest ends with TEN)
				words.append(["other", "curve", "shooter"][rng.randi() % 3] if name in CALLS else ["event", "again"][rng.randi() % 2])
			elif i < ECLInstructions.DEST_ARGS.get(name, 0):
				words.append("$%d" % rng.randi_range(0, 63))
			elif name == "CAK" and i == 0:
				words.append(str(rng.randi_range(0, 8)))
			elif name in ECLParser.REST_IS_TEXT or (name == "CRD" and i == 1):
				words.append("Boss")
			else:
				words.append(absurd(rng))
		if has_text:
			words.append("| " + ("AB.A/..A./BBBB" if name == "TMP" else text))
		lines.append(" ".join(words))
		if rng.randi() % 3 == 0:
			lines.append("SPR 8 0 px(1)")
		if rng.randi() % 4 == 0:
			lines.append("PAU 1")
	return "\n".join(lines) + """
JMP last
other:
PAU 1
SPA $32 $33 px(1) $34
RET 5 6
again:
LFX $32 px(200) px(8) 3 20
ENM $33 $34 5 last
TEN
event:
SPA $32 $33 px(1) $34
PAU 1
BVA 0 $35
BVA 0 255
$40 = other_bullet(2)
TEN
shooter:
BGP 3
LFX $32 px(200) px(8) 3 20
ENM $33 $34 5 last
RET $NEW -1
curve:
RET (cos($32, 900) / 2) ($32 * 9)
last:
SPR 5 $32 px(2)
PAU 1000
"""

func test_absurd(_cards: PackedStringArray) -> void:
	OS.add_logger(listener)
	var first: int = runner.number_after("--first-seed", 1)
	var count: int = runner.number_after("--seeds", frames(ABSURD_SEEDS))
	var usual := ECLInstructions.Opcodes.keys().filter(func(n): return not n in NOT_ABSURD)
	var scripts := 0
	var refused := 0
	var wrong := 0
	for s in range(first, first + count):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var names := usual.duplicate()
		for k in range(names.size() - 1, 0, -1):   # shuffled, from the seed
			var other := rng.randi() % (k + 1)
			var kept: String = names[k]
			names[k] = names[other]
			names[other] = kept
		for from in range(0, names.size(), PER_SCRIPT):
			var text := make_absurd(names.slice(from, from + PER_SCRIPT), rng)
			trace("seed %d, script %d" % [s, from])
			if OS.get_cmdline_user_args().has("--show"):
				printerr(text)
			listener.forget()
			ECLScripts.clear()
			var id := ECLParser.compile_file("absurd", text)
			var problem := ""
			scripts += 1
			if id == -1:
				refused += 1
				problem = "refused without a message" if listener.ours.is_empty() else ""
			else:
				problem = CodeCheck.enemy_problems(id)
				if problem == "":
					var before := Time.get_ticks_msec()
					problem = play_script(id, rng.randi() % 5 == 0, ABSURD_FRAMES)
					trace("took %d ms" % (Time.get_ticks_msec() - before))
			if listener.internal.size() > 0:
				problem = "internal error: " + listener.internal[0]
			if problem != "":
				wrong += 1
				if wrong <= 25:
					fail("absurd: seed %d: %s\n%s" % [s, problem, "\n".join(text.split("\n").slice(4, text.split("\n").find("JMP last")))])
	for s in range(first, first + count):
		trace("seed %d, the player's" % s)
		var problem := try_absurd_player(s)
		if problem != "":
			wrong += 1
			fail("absurd: seed %d, the player's: %s" % [s, problem])
	OS.remove_logger(listener)
	ECLScripts.clear()
	if wrong == 0:
		print("  ok %d scripts of absurd values from seed %d: %d refused, the others play" % [scripts, first, refused])

# A shot type and a bomb whose instructions get absurd values. "" or what's wrong
func try_absurd_player(from: int) -> String:
	listener.forget()
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	var character := Character.load_id("reimu")
	for kind in [PlayerScript.Kind.SHOT, PlayerScript.Kind.BOMB]:
		var lines := PackedStringArray(["REP"])
		for entry in PlayerScript.INSTRUCTIONS:
			var name: String = entry[0].get_slice(" ", 0)
			if name in ["JMP", "REP", "END"] or (kind == PlayerScript.Kind.SHOT and name in PlayerScript.BOMB_ONLY):
				continue
			var limits: Array = PlayerScript.ARG_COUNT[PlayerScript.Op[name]]
			var words := PackedStringArray([name])
			for k in rng.randi_range(limits[0], limits[1]):
				words.append("($0 - %d)" % rng.randi_range(0, 99) if rng.randi() % 4 == 0 else str(ABSURD[rng.randi() % ABSURD.size()]))
			lines.append(" ".join(words) if name != "PAU" else "PAU 1")
			lines.append("$0 += 1")
			if rng.randi() % 2 == 0:
				lines.append("SHT 0 0 0 (-1024) px(8) 3")
		lines.append_array(["PAU 1", "END"])
		var script := PlayerScript.compile("absurd", "\n".join(lines), {}, kind)
		if script == null:
			return "refused: " + "; ".join(listener.ours)
		var problem := CodeCheck.player_problems(script)
		if problem != "":
			return problem
		if kind == PlayerScript.Kind.SHOT:
			character.shot_script = script
		else:
			character.bomb_script = script
	var game: GameState = Scenario.new(12345)
	game.player.character = character
	game.enemies.spawn(Vector2i(192 * 256, 100 * 256), 1000, 0, 32 * 256, 0, true)
	for f in PLAYED:
		if f % 10 == 0:
			game.bullets.spawn(Vector2i(192 * 256, 200 * 256), f * 60, 256)
		game.step(PlayerState.IN_SHOT | (PlayerState.IN_BOMB if f == 20 else 0) | (PlayerState.IN_FOCUS if f % 20 > 10 else 0))
	return "internal error: " + listener.internal[0] if listener.internal.size() > 0 else ""
