extends RefCounted
class_name PlayerScript

# ---------------------------------------------------------------------------
# Player scripts: how a character's shot type fires and what its bomb does,
# in a small ECL-like language with only the tools a player needs. Nobody
# has to write it: a character's shots and bombs are .ir5f classes (ShotType,
# Bomb), and StgCompiler turns them into this text when the character is
# loaded (Character). Run by PlayerShots, one thread for the shot, one for
# the bomb.
#
# Shot script: runs while the shot button is held, fires shots and waits
# with PAU. Reaching its end = back to the top (at once, but at most once a
# frame). When the button is released, it starts over from the top next time
# (variables back to 0, homing off), but a PAU in progress still has to
# finish first, so tapping can't fire faster than holding.
#
#   # Reimu: two needles, then the options, every 4 frames
#   SHT 0 px(-6) px(-16) UP px(20) 2
#   SHT 0 px(6) px(-16) UP px(20) 2
#   $0 = 0
#   REP $OPTIONS
#       SHO $0 1 0 0 UP px(10) 1
#       $0 += 1
#   END
#   PAU 4
#
# Bomb script: starts when the bomb is used and runs until its end or the
# end of the bomb (Character.bomb_frames), whichever comes first. It
# has the shot tools plus CLR, DMG, INV, COL, SFX and SCL (bomb
# scripts only). What a bomb looks like is its shots: big ones (SSZ) that go through
# enemies (PRC) and wipe out bullets as they fly (SCL). Shots fired by the
# bomb script vanish when the bomb ends. What follows the label __on_end (if
# there's one) runs once at that moment, up to its first PAU.
#
#   # Clears everything and hurts every enemy, every frame of the bomb
#   SFX SPELL_CARD
#   REP
#       CLR
#       DMG 4 1
#       PAU 1
#   END
#
# Sprites are numbers: the character's "sprites" list in its JSON ("art"),
# from 0. A sprite given a "name" there can be written by name too.
# Units as in ECL: 256 = 1 px (write px(6)), angles 0-4095 for a full turn
# (write deg(90)), 0 = right, 1024 = down. Names: UP DOWN LEFT RIGHT, the
# sprites' names, and the sound names (SFX).
# Variables: $0-$31 (the script's own), and read-only $FOCUS (1 while focused),
# $POWER (0-400), $OPTIONS (how many the player has), $T (frames since the
# script started). Expressions as in ECL: + - * / % comparisons && || ! and
# abs min max clamp sin cos angle dist px deg (no rand: a player's shots and
# bombs are the same every time). Assignments: $0 = EXPR, $0 += EXPR (also
# -= *= /= %=). An argument with spaces must be in parentheses: (UP - deg(10)).
# ---------------------------------------------------------------------------

# The instructions: signature, what it does, defaults of omitted arguments
const INSTRUCTIONS := [
	["SHT SPRITE X Y ANGLE SPEED DAMAGE [RADIUS]", "fire a shot from the player, X Y away from its center; SPEED per frame; RADIUS 0 = the sprite's (JSON)"],
	["SHO OPTION SPRITE X Y ANGLE SPEED DAMAGE [RADIUS]", "the same from option OPTION (0 = the first); nothing if the player doesn't have that option"],
	["HOM DELAY [EASE TURN GROWTH RAMP]", "the next shots home on the nearest enemy after flying straight DELAY frames; HOM -1 = straight again", { 1: 6, 2: 64, 3: 16, 4: 6 }],
	["PAU FRAMES", "wait FRAMES frames"],
	["JMP LABEL [CONDITION]", "jump to LABEL (only if CONDITION isn't 0)", { 1: 1 }],
	["REP [COUNT]", "repeat until END, COUNT times (no COUNT = forever)"],
	["END", "end of the REP block"],
	["CLR [RADIUS]", "bomb: clear the bullets and lasers within RADIUS of the player (0 or none = the whole field); each bullet scores PlayerRules.CANCEL_POINTS"],
	["DMG DAMAGE [BOSS_DAMAGE] [RADIUS]", "bomb: damage every enemy that can be shot within RADIUS of the player (0 or none = anywhere); bosses take BOSS_DAMAGE (-1 or none = DAMAGE)", { 1: -1 }],
	["INV FRAMES", "bomb: the player stays invincible for at least FRAMES more frames"],
	["COL FRAMES", "bomb: every item flies to the player for FRAMES frames"],
	["SFX SOUND [VOLUME PITCH SPEED]", "bomb: play a sound (the ECL names: SPELL_CARD, CHARGE...); VOLUME, PITCH and SPEED as in ECL, 256 = as it is", { 1: 256, 2: 256, 3: 256 }],
	["SSZ SIZE", "the next shots' size, 256 = normal (512 = twice as big); their hitbox grows with them"],
	["PRC FRAMES", "the next shots pierce: they go through enemies, hitting at most once every FRAMES frames (0 = off: gone on their first hit)"],
	["SCL RADIUS", "bomb: the next shots clear the bullets and lasers within RADIUS of them as they fly (0 = off)"],
	["ACC ACCEL [MAX_SPEED FRAMES]", "the next shots speed up by ACCEL every frame, up to MAX_SPEED (0 = no limit), for FRAMES (0 = as long as they fly); homing shots only while they chase an enemy; without one, they slow down and wait. ACC 0 = off"],
	["TRN TURN [FRAMES]", "the next shots turn by TURN every frame, for FRAMES (0 = as long as they fly); homing shots only while they don't chase an enemy. TRN 0 = off"],
	["GRV STRENGTH [ANGLE]", "the next shots fall: a constant pull toward ANGLE (default DOWN), like BGR for bullets. GRV 0 = off", { 1: 1024 }],
	["WLL WALLS BOUNCES WRAPS", "the next shots bounce off the edges of the field BOUNCES times, or come back on the other side WRAPS times. WALLS: which edges, LEFT 1 + RIGHT 2 + TOP 4 + BOTTOM 8 (ALL_WALLS). WLL 0 0 0 = off"],
	["EXP RADIUS [NEAR]", "the next shots don't hit what they touch: they explode NEAR the center of an enemy (default px(8)), or when the bomb ends. The explosion does the shot's DAMAGE to every enemy within RADIUS; a bomb's also clears the bullets there. EXP 0 = off", { 1: 2048 }],
	["BEM FRAMES", "the next shots are beams: for FRAMES, they stay on the player or the option they come from and reach the edge of the field, hitting everything in them every PRC frames (each frame if it's 0). SPEED, ACC, HOM, TRN, GRV, WLL and EXP do nothing to them. The shot type's are gone when the button is released. BEM 0 = off"],
]
# What each name stands for (its capitals spell it, as ECLInstructions.MEANINGS)
const MEANINGS := {
	"SHT": "SHoT", "SHO": "SHot from Option", "HOM": "HOMing", "PAU": "PAUse",
	"JMP": "JuMP", "REP": "REPeat", "END": "END of block", "CLR": "CLeaR",
	"DMG": "DaMaGe", "INV": "INVincible", "COL": "COLlect items", "SFX": "Sound FX",
	"SSZ": "Shot SiZe", "PRC": "PieRCe", "SCL": "Shots CLear",
	"ACC": "ACCelerate", "EXP": "EXPlode",
	"TRN": "TuRN", "GRV": "GRaVity", "WLL": "WaLLs", "BEM": "BEaM",
}

# Where the end of a bomb starts (its on_end)
const END_LABEL := "__on_end"

# Instructions only bomb scripts may use
const BOMB_ONLY := ["CLR", "DMG", "INV", "COL", "SFX", "SCL"]

# What a script is for
enum Kind { SHOT, BOMB }
# HOM in detail: once flying, each frame the shot turns 1/EASE of the way to
# its target, at most TURN angle units. Every RAMP frames the share grows
# (1/6 -> 1/5 ...) and the cap grows by GROWTH a frame, so a miss never
# orbits its target.

# Opcodes: SET (assignments) then INSTRUCTIONS' order
enum Op { SET, SHT, SHO, HOM, PAU, JMP, REP, END, CLR, DMG, INV, COL, SFX, SSZ, PRC, SCL, ACC, EXP, TRN, GRV, WLL, BEM }

# Variables, by slot
const LOCAL_VARS := 32
const VAR_FOCUS := LOCAL_VARS
const VAR_POWER := LOCAL_VARS + 1
const VAR_OPTIONS := LOCAL_VARS + 2
const VAR_T := LOCAL_VARS + 3
const VAR_COUNT := LOCAL_VARS + 4
const BUILTINS := { "$FOCUS": VAR_FOCUS, "$POWER": VAR_POWER, "$OPTIONS": VAR_OPTIONS, "$T": VAR_T }

const LOOP_DEPTH := 8               # REP blocks inside each other, at most
const LOOP_WATCHED_FROM := 500      # after this many, it looks for the loop that never waits, to say where it is
const MAX_STEPS_PER_FRAME := 1000   # instructions run in one frame before it's stopped (a loop without PAU)

# Argument kinds (2 bits each, like ECL): a value, a variable, an expression
const ARG_CONST := 0
const ARG_VAR := 1
const ARG_EXPR := 2

# Read from INSTRUCTIONS at startup
static var ARG_COUNT := {}    # Op -> [minimum, maximum]
static var DEFAULTS := {}     # Op -> { argument index: value }
static var SIZE := {}         # Op -> ints taken in the code
static var VARS := {}         # name -> slot, for the expression compiler

var source: ScriptLines          # where the code comes from
var end_address := -1            # where END_LABEL is, -1 = nowhere
var code := PackedInt32Array()   # op | kinds << 8, then one int per argument, then hidden values
var exprs := PackedInt32Array()  # compiled expressions: at an offset, the length then the code

# Reads the instruction table
static func _static_init() -> void:
	for entry in INSTRUCTIONS:
		var words: PackedStringArray = entry[0].replace("[", " [ ").replace("]", " ] ").split(" ", false)
		var op: int = Op[words[0]]
		var required := 0
		var total := 0
		var optional := false
		for w in words.slice(1):
			if w == "[":
				optional = true
			elif w == "]":
				optional = false
			else:
				total += 1
				if not optional:
					required += 1
		ARG_COUNT[op] = [required, total]
		DEFAULTS[op] = entry[2] if entry.size() > 2 else {}
		SIZE[op] = 1 + total + (2 if op == Op.REP else 0)   # REP: + the address after its END, + forever
	ARG_COUNT[Op.SET] = [2, 2]
	DEFAULTS[Op.SET] = {}
	SIZE[Op.SET] = 3
	for k in LOCAL_VARS:
		VARS["$%d" % k] = k
	VARS.merge(BUILTINS)

# Compiles a script's text (a Kind: SHOT or BOMB); null (with errors
# reported) if it has mistakes.
# names: what the script may write for sprites (name -> number)
# source (.ir5f files): where each line comes from
static func compile(p_path: String, text: String, names: Dictionary, kind: int, p_source: ScriptLines = null) -> PlayerScript:
	var s := PlayerScript.new()
	if p_source == null:
		p_source = ScriptLines.new()
		p_source.files = PackedStringArray([p_path])
	s.source = p_source
	var all_names := { "UP": Math.UP, "DOWN": GameBoard.QUARTER_TURN, "LEFT": GameBoard.QUARTER_TURN * 2, "RIGHT": 0, "ALL_WALLS": ECLNames.Walls.ALL }
	all_names.merge(AssetList.sounds)
	all_names.merge(names)
	var labels := {}
	var holes := []        # [code position, label, line]
	var open_loops := []   # [hidden end slot, line]
	var ok := true
	var line_index := 0
	var line_number := 0
	for raw in text.split("\n"):
		line_index += 1
		line_number = p_source.line_of(line_index)
		var line := raw
		if line.find("#") != -1:
			line = line.left(line.find("#"))
		line = line.strip_edges()
		if line.is_empty():
			continue
		var where := "PlayerScript %s: " % p_source.written(line_number)
		if line.ends_with(":") and not " " in line:
			var label := line.left(-1)
			if labels.has(label):
				push_error(where + "label '%s' twice" % label)
				ok = false
			labels[label] = s.code.size()
			continue
		p_source.add(s.code.size(), line_number)
		var words := ECLExpr.split_words(line)
		# $A = EXPR, $A += EXPR...
		if words.size() >= 3 and words[0].begins_with("$") and ECLExpr.ASSIGN_OPS.has(words[1]):
			var dest: int = VARS.get(words[0], -1)
			if dest == -1 or dest >= LOCAL_VARS:
				push_error(where + "can only assign to $0-$%d, got '%s'" % [LOCAL_VARS - 1, words[0]])
				ok = false
				continue
			var right := line.substr(line.find(words[1], words[0].length()) + words[1].length()).strip_edges()
			if ECLExpr.ASSIGN_OPS[words[1]] != "":
				right = "%s %s (%s)" % [words[0], ECLExpr.ASSIGN_OPS[words[1]], right]
			var error := []
			var value := s.compile_arg(right, all_names, error)
			if not error.is_empty():
				push_error(where + str(error[0]))
				ok = false
				continue
			s.code.append_array([Op.SET | (value[0] << (8 + 2)), dest, value[1]])
			continue
		if not Op.has(words[0]) or words[0] == "SET":
			push_error(where + "unknown instruction '%s' (player scripts have: %s)" % [words[0], " ".join(INSTRUCTIONS.map(func(e): return e[0].get_slice(" ", 0)))])
			ok = false
			continue
		if kind == Kind.SHOT and words[0] in BOMB_ONLY:
			push_error(where + "%s is for bomb scripts only" % words[0])
			ok = false
			continue
		var op: int = Op[words[0]]
		var given := words.size() - 1
		var limits: Array = ARG_COUNT[op]
		if given < limits[0] or given > limits[1]:
			push_error(where + "%s takes %s arguments, got %d" % [words[0], str(limits[0]) if limits[0] == limits[1] else "%d to %d" % limits, given])
			ok = false
			continue
		var start := s.code.size()
		s.code.append(op)
		var kinds := 0
		for i in limits[1]:
			if i >= given:
				s.code.append(DEFAULTS[op].get(i, 0))
			elif op == Op.JMP and i == 0:
				holes.append([s.code.size(), words[1], line_number])
				s.code.append(-1)
			else:
				var error := []
				var value := s.compile_arg(words[i + 1], all_names, error)
				if not error.is_empty():
					push_error(where + "argument %d of %s ('%s'): %s" % [i + 1, words[0], words[i + 1], error[0]])
					ok = false
					value = [ARG_CONST, 0]
				s.code.append(value[1])
				kinds |= value[0] << (2 * i)
		s.code[start] |= kinds << 8
		match op:
			Op.REP:
				open_loops.append([s.code.size(), line_number])
				s.code.append(-1)                       # the address after the END
				s.code.append(1 if given == 0 else 0)   # forever
			Op.END:
				if open_loops.is_empty():
					push_error(where + "END without REP")
					ok = false
				else:
					s.code[open_loops.pop_back()[0]] = s.code.size()
	for loop in open_loops:
		push_error("PlayerScript %s: REP is never closed with END" % p_source.written(loop[1]))
		ok = false
	for hole in holes:
		if labels.has(hole[1]):
			s.code[hole[0]] = labels[hole[1]]
		else:
			push_error("PlayerScript %s: unknown label '%s'" % [p_source.written(hole[2]), hole[1]])
			ok = false
	s.end_address = labels.get(END_LABEL, -1)
	if ok and s.code.is_empty():
		push_error("PlayerScript %s: the script is empty" % p_path)
		ok = false
	return s if ok else null

# One argument: [kind, value] (a constant, a variable slot, or an offset in exprs)
func compile_arg(text: String, names: Dictionary, error: Array) -> Array:
	if text.is_valid_int():
		return [ARG_CONST, text.to_int()]
	if VARS.has(text):
		return [ARG_VAR, VARS[text]]
	if names.has(text):
		return [ARG_CONST, names[text]]
	var expr := ECLExpr.compile_expr(text, error, VARS, names, true)
	if not error.is_empty():
		return []
	var folded := ECLExpr.fold(expr)
	if folded[0]:
		return [ARG_CONST, folded[1]]
	var offset := exprs.size()
	exprs.append(expr.size())
	exprs.append_array(expr)
	return [ARG_EXPR, offset]

# ---------------------------------------------------------------------------
# Running (the thread's state is PlayerShots')
# ---------------------------------------------------------------------------

# Argument i of the instruction at pc
func arg(pc: int, i: int, vars: PackedInt32Array) -> int:
	var raw := code[pc + 1 + i]
	match (code[pc] >> (8 + 2 * i)) & 3:
		ARG_VAR:
			return vars[raw]
		ARG_EXPR:
			return eval_expr(raw, vars, pc)
	return raw

# Reports a mistake found at pc
func error(pc: int, message: String, in_stg := "") -> void:
	ScriptReport.error_on(source, source.line_at(pc), message, in_stg)

# Computes a compiled expression (ECLExpr.Expr), like EclVM.eval_expr
@warning_ignore("integer_division")
func eval_expr(offset: int, vars: PackedInt32Array, pc: int) -> int:
	var st := PackedInt32Array()
	st.resize(exprs[offset])   # never deeper than the expression is long
	var sp := 0
	var i := offset + 1
	var end := offset + 1 + exprs[offset]
	while i < end:
		var op := exprs[i]
		match op:
			ECLExpr.Expr.E_CONST:
				st[sp] = exprs[i + 1]
				sp += 1
				i += 2
				continue
			ECLExpr.Expr.E_VAR:
				st[sp] = vars[exprs[i + 1]]
				sp += 1
				i += 2
				continue
			ECLExpr.Expr.E_ITEM:
				st[sp - 1] = exprs[i + 2 + posmod(st[sp - 1], exprs[i + 1])]
				i += 2 + exprs[i + 1]
				continue
			ECLExpr.Expr.E_NEG:
				st[sp - 1] = -st[sp - 1]
			ECLExpr.Expr.E_NOT:
				st[sp - 1] = int(st[sp - 1] == 0)
			ECLExpr.Expr.E_FN:
				match exprs[i + 1]:
					0: st[sp - 1] = absi(st[sp - 1])
					1:
						sp -= 1
						st[sp - 1] = mini(st[sp - 1], st[sp])
					2:
						sp -= 1
						st[sp - 1] = maxi(st[sp - 1], st[sp])
					3:
						sp -= 2
						st[sp - 1] = clampi(st[sp - 1], st[sp], st[sp + 1])
					5:
						sp -= 1
						st[sp - 1] = Math.isin(st[sp - 1]) * st[sp] / GameBoard.TRIG_SCALE
					6:
						sp -= 1
						st[sp - 1] = Math.icos(st[sp - 1]) * st[sp] / GameBoard.TRIG_SCALE
					7:
						sp -= 1
						st[sp - 1] = Math.iatan2(st[sp - 1], st[sp])
					8:
						sp -= 1
						st[sp - 1] = Math.isqrt(st[sp - 1] * st[sp - 1] + st[sp] * st[sp])
					9: st[sp - 1] *= GameBoard.UNIT
					10: st[sp - 1] = st[sp - 1] * GameBoard.ANGLE_UNIT / 360
					11:
						sp -= 2
						st[sp - 1] = st[sp] if st[sp - 1] != 0 else st[sp + 1]
				i += 2
				continue
			_:
				sp -= 1
				if (op == ECLExpr.Expr.E_DIV or op == ECLExpr.Expr.E_MOD) and st[sp] == 0:
					error(pc, "division by zero: the result is 0")
				st[sp - 1] = ECLExpr.apply_binary(op, st[sp - 1], st[sp])
		i += 1
	return st[0]
