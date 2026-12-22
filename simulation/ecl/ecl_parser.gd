extends RefCounted
class_name ECLParser

# Compiled scripts, shared by the whole game
static var scripts: Array[PackedInt32Array]
# Text used by scripts (spell card names), indexed by the value compiled into CRD
static var strings: PackedStringArray
static var made_from := {}   # number of a string -> what was made from it (TerrainState.read_map)
static var texts := {}     # number -> text (TXT): the ones kept in variables
# Compiled expressions of every script: at an expression's offset, its length
# then its code (see Expr). Arguments of kind ARG_EXPR hold such an offset.
static var exprs: PackedInt32Array
# Labels of every script (name -> address), indexed like `scripts`
static var script_labels: Array[Dictionary]
# The path of every script, indexed the same: as if it was in res://ecl
static var script_paths: PackedStringArray
# How many of the $32-$63 each script uses, indexed the same (what a CAL saves)
static var script_locals := PackedInt32Array()
static var locals_used := 0   # by the one being compiled
# Files already loaded (full path -> script ID), and files being loaded (to catch USE loops)
static var loaded_paths: Dictionary = {}
static var loading_paths: Dictionary = {}

# Script ID and start address packed in one int
const SCRIPT_SHIFT := 1 << 20

# ---------------------------------------------------------------------------
# Names usable as arguments
# Bullet types must stay in the same order as the sprite sheet rows:
# the 16x16 ones (bullet_16.png), then the 32x32 ones (bullet_32.png, from
# BIG_ORB), then the 64x64 ones (bullet_64.png, from HUGE_ORB).
# Colors follow the sheets' column order (the same on both sheets).
# Every name must be unique across all these tables.
# ---------------------------------------------------------------------------

# Names usable in scripts (same order as the sheets)
enum BulletTypes {
	CRYSTAL, GEMSTONE, LASER, ARROWHEAD, RING, ORB, RICE, INVERTED_RICE, SMALL_ORB, OFUDA, KUNAI, BULLET, STAR,
	DART, COIN, FLASH,
	BIG_ORB, BUTTERFLY, KNIFE, YIN_YANG, ARROW, HEART, BIG_RICE, QUAVER, REST, BIG_STAR, BIG_FLASH,
	HUGE_ORB, HUGE_FLASH, HUGE_YIN_YANG, HUGE_INVERTED_ORB,
}
enum BulletColors { PINK, TEAL, RED, BLUE, YELLOW, GREEN, WHITE, CYAN, ORANGE, PURPLE }
enum Easing {
	LINEAR, IN, OUT, IN_OUT,
	IN_CUBIC, OUT_CUBIC, IN_OUT_CUBIC,
	IN_SINE, OUT_SINE, IN_OUT_SINE,
	IN_BACK, OUT_BACK,
	SMOOTH,
}
enum Rotation { NONE, FIXED, AIMED, SPIN, SPIN_R }
enum Walls { LEFT = 1, RIGHT = 2, SIDES = 3, TOP = 4, BOTTOM = 8, TOP_BOTTOM = 12, ALL = 15 }
enum WallModes { BOUNCE = 1, WRAP = 2, BOUNCE_EDGE = 3 }   # (BulletState.WallMode)
enum Steps { HOLD, ACCEL, CURVE, SPEED, TURN, ANGLE, AIM, LOOK, EMIT, POP, HOME, SIZE, FADE, FOLLOW }
enum Targets { LASERS, BULLETS }
# Where bullets spawned on a curve fly (SPC), ANGLE added to it
enum CurveDirections { ACROSS, ALONG, OUTWARD, EXPAND, PARALLEL, AT_PLAYER }
enum Reactions { REFLECT, BURST }
enum Screen { DARK, ROTATE, FLIP_X, FLIP_Y, SHAKE }
# Where an enemy's health bar is (EHB)
enum HealthBars { BAR_HIDDEN, BAR_TOP, BAR_AROUND, BAR_ABOVE }
# How it shows where the next attacks start (EHB)
enum BarStyles { BAR_COLORS, BAR_NOTCHES }
# When a team of bosses goes to its next attacks (ETB): once all of them are down, or one
enum TeamRules { ALL_DOWN, ONE_DOWN }
# Spell cards (CTY)
enum CardTypes { REGULAR, TIMEOUT, LAST_WORD }
# What an effect is on (SLE), and the effects
enum Layers { LAYER_BACKGROUND, LAYER_LASERS, LAYER_SHOTS, LAYER_ENEMIES, LAYER_PLAYER, LAYER_BULLETS, LAYER_EVERYTHING }
enum LayerFx { FX_BLUR, FX_PIXELATE, FX_WAVE, FX_HUE, FX_SATURATION, FX_BRIGHTNESS, FX_OPACITY }
# What PRL changes: the rules (PlayerState.rule), then what the player has
enum Rules { CAN_BOMB, CAN_SHOOT, CAN_FOCUS, GRAZE_POINTS, COLLECT_LINE, DEATH_POWER_LOSS, SET_LIVES, SET_BOMBS, SET_POWER, SET_SCORE }
enum PlayerEvents { PLAYER_HIT, PLAYER_BOMB, PLAYER_GRAZE, PLAYER_BOUNCE }   # EPL
# Spawn effect lengths for BSP, in frames (any number works too)
enum SpawnEffects { FAST = 8, NORMAL = 16, SLOW = 32 }
# Sound effects (SFX): their files are listed in SoundPlayer.FILES, same order
enum Sounds {
	ATTACK_DARK, ATTACK_MID, ATTACK_BRIGHT,
	LASER_LONG, LASER_SHORT,
	CHARGE,
	TWINKLE, TWINKLE_SWEEP, TWINKLE_SHORT,
	SPELL_CARD, DEFEATED, DEAD, ONE_UP,
	BONUS, BONUS_2,
	CAUTION, HORN, ENERGY,
	GRAZE, ITEM, PLAYER_SHOT, DAMAGE, POWER_UP, TIME_STOP,   # played by the player's rules; scripts can use them too
}
# Stage background (G commands). The art of each name: SceneryCatalog, same order.
enum Sides { FLOOR, CEILING, LEFT_WALL, RIGHT_WALL, WALLS, ALL_SIDES }
enum Surfaces { STONE_FLOOR, WOOD_FLOOR, BRICK_WALL, SHOJI_WALL, BEAM_CEILING, STARS, WATER }
enum Images { CITY_NIGHT, DAWN_PEAKS }
enum Props { PILLAR, LANTERN, ICE_SHARD, CLOUD }
enum SpellBacks { SIGIL, STARFIELD }
enum SceneryOff { CORRIDOR = 1000, OFF = 1000 }   # GIM CORRIDOR, GSC OFF (-1 works too)
# Background effects (GFX), same order as SceneryState's FX_ params
enum Effects { BLUR, GLOW, GLOW_LEVEL, GLOW_SIZE, SATURATION, CONTRAST, VIGNETTE, VIGNETTE_SIZE, WOBBLE, WOBBLE_SPEED, HAZE, HAZE_SPEED }

const NAME_TABLES := [BulletTypes, BulletColors, Easing, Rotation, Walls, WallModes, Steps, Targets, CurveDirections, Reactions, Screen, HealthBars, BarStyles, TeamRules, CardTypes, PlayerEvents, Rules, Layers, LayerFx, SpawnEffects, Sounds, Sides, Surfaces, Images, Props, SpellBacks, SceneryOff, Effects]

# ---------------------------------------------------------------------------
# Instructions: see ECLInstructions (signatures, argument counts, defaults and
# documentation, all in one table). 3 letters, the first one is the family:
#   M movement, J jumps and subroutines, T threads, B bullet setup,
#   S shots, L lasers, X bullets already fired, E enemies,
#   then REP / END (loop blocks), SET, the spell card / screen instructions
#   (CRD, CEN, SCR), sound (SFX), PAU, and G: the stage background.
# Most arithmetic is done with expressions instead of instructions:
#   $32 = $AIM - deg(30)          (assignment, same as SET)
#   SPF 5 $AIM px(2) 300         (any argument can be an expression)
# ---------------------------------------------------------------------------

const Opcodes := ECLInstructions.Opcodes

# Instructions with a text: the whole rest of the line, or what follows |
const REST_IS_TEXT := ["ENA", "CGO", "SEC"]
const TEXT_AFTER_BAR := ["DSY", "DCH", "TMP", "RST", "DRT", "PNL"]

# Instructions that were removed, with what to write instead
const REMOVED := {
	"MREL": "MOV $X+DX $Y+DY FRAMES EASE",
	"JZER": "JMP LABEL VALUE==0", "JEQU": "JMP LABEL A==B", "JLES": "JMP LABEL A<B",
	"JLOP": "REP COUNT ... END (or $A -= 1 and JMP LABEL $A>0)",
	"SAIM": "SPF AMOUNT $AIM SPREAD SPEED",
	"BAIM": "steps: BSQ HOLD AFTER, BSQ SPEED PAU 0, BSQ AIM 0 SPEED",
	"BCHG": "steps: BSQ HOLD AFTER, BSQ LOOK 0 TYPE COLOR",
	"BBNC": "BWL BOUNCE WALLS COUNT", "BWRP": "BWL WRAP WALLS COUNT",
	"XSPD": "XSQ GROUP SPEED 0 SPEED", "XTRN": "XSQ GROUP TURN 0 ANGLE", "XAIM": "XSQ GROUP AIM 0 SPEED",
	"XLOK": "XSQ GROUP LOOK 0 TYPE COLOR", "XPOP": "XSQ GROUP POP 0 VALUE",
	"XSIZ": "XSQ GROUP SIZE FRAMES SIZE", "XALP": "XSQ GROUP FADE FRAMES ALPHA",
	"VADD": "$A += VALUE", "VSUB": "$A -= VALUE", "VMUL": "$A *= VALUE", "VDIV": "$A /= VALUE",
	"VMOD": "$A %= VALUE", "VABS": "$A = abs($A)", "VMIN": "$A = min($A, VALUE)", "VMAX": "$A = max($A, VALUE)",
	"VRND": "$A = rand(MIN, MAX)",
	"GANG": "$A = angle(DX, DY)", "GDST": "$A = dist(DX, DY)", "GSIN": "$A = sin(ANGLE, LENGTH)",
	"GCOS": "$A = cos(ANGLE, LENGTH)", "GPOL": "$A = X + cos(ANGLE, DIST) and $B = Y + sin(ANGLE, DIST)",
}

# Old 3-letter instructions that were removed
const REMOVED_OLD := { "MVR": "MOV $X+DX $Y+DY FRAMES EASE", "JMZ": "JMP LABEL VALUE==0", "JME": "JMP LABEL A==B", "JLT": "JMP LABEL A<B", "JLP": "REP COUNT ... END", "SPH": "SPF AMOUNT $AIM SPREAD SPEED", "BAI": "steps: BSQ HOLD AFTER, BSQ SPEED WAIT 0, BSQ AIM 0 SPEED", "BCH": "steps: BSQ HOLD AFTER, BSQ LOOK 0 TYPE COLOR", "BBN": "BWL BOUNCE WALLS COUNT", "BWR": "BWL WRAP WALLS COUNT", "ADD": "$A += VALUE", "SUB": "$A -= VALUE", "MUL": "$A *= VALUE", "DIV": "$A /= VALUE", "MOD": "$A %= VALUE", "ABS": "$A = abs($A)", "MIN": "$A = min($A, VALUE)", "MAX": "$A = max($A, VALUE)", "RND": "$A = rand(MIN, MAX)", "ANG": "$A = angle(DX, DY)", "DST": "$A = dist(DX, DY)", "SIN": "$A = sin(ANGLE, LENGTH)", "COS": "$A = cos(ANGLE, LENGTH)" }

# 4-letter names used for a while, only for a helpful error message
const RENAMED := { "MOVE": "MOV", "MRND": "MRN", "MBND": "MBD", "MVEL": "MVS", "MTRN": "MVT", "MORB": "MVC", "MPAR": "MVP", "JUMP": "JMP", "CALL": "CAL", "RETN": "RET", "LOOP": "REP", "LEND": "END", "TNEW": "TGO", "TEND": "TEN", "TKIL": "TKA", "BLOK": "BST", "BHIT": "BHB", "BOFF": "BOF", "BDEL": "BDL", "BACC": "BAC", "BCRV": "BCV", "BGRV": "BGR", "BWAL": "BWL", "BRND": "BRN", "BSTP": "BSQ", "BRST": "BRS", "BGRP": "BGP", "BEVT": "BEV", "BORB": "BOR", "BSIZ": "BSZ", "BALP": "BAL", "BRCT": "BRC", "SONE": "SPA", "SRNG": "SPR", "SFAN": "SPF", "SLAY": "SPL", "LFIX": "LFX", "LSHT": "LSH", "LCRV": "LCV", "XCLR": "XCL", "XFRZ": "XFZ", "XSET": "XSQ", "ESPN": "ENM", "EDEL": "EDL", "VSET": "SET", "SPEL": "CRD", "SEND": "CEN", "SCRN": "SCR", "WAIT": "PAU", "INVRICE": "INVERTED_RICE" }

const BUILTIN_VARS := {
	"$X": EnemyManager.VAR_X,
	"$Y": EnemyManager.VAR_Y,
	"$PX": EnemyManager.VAR_PX,
	"$PY": EnemyManager.VAR_PY,
	"$T": EnemyManager.VAR_T,
	"$SLAVE": EnemyManager.VAR_SLAVE,
	"$PARX": EnemyManager.VAR_PARX,
	"$PARY": EnemyManager.VAR_PARY,
	"$AIM": EnemyManager.VAR_AIM,
	"$FW": EnemyManager.VAR_FW,
	"$FH": EnemyManager.VAR_FH,
	"$CX": EnemyManager.VAR_CX,
	"$CY": EnemyManager.VAR_CY,
	"$HP": EnemyManager.VAR_HP,
	"$LVL": EnemyManager.VAR_LVL,
	"$DIST": EnemyManager.VAR_DIST,
	"$RANG": EnemyManager.VAR_RANG,
	"$TIME": EnemyManager.VAR_TIME,
	"$ENEMIES": EnemyManager.VAR_ENEMIES,
	"$BOSS": EnemyManager.VAR_BOSS,
	"$PHP": EnemyManager.VAR_PHP,
	"$SELFX": EnemyManager.VAR_SELFX,
	"$SELFY": EnemyManager.VAR_SELFY,
	"$BOSSX": EnemyManager.VAR_BOSSX,
	"$BOSSY": EnemyManager.VAR_BOSSY,
	"$BOSSHP": EnemyManager.VAR_BOSSHP,
	"$MOVING": EnemyManager.VAR_MOVING,
	"$NEW": EnemyManager.VAR_NEW,
	"$LASER": EnemyManager.VAR_LASER,
	"$RES": EnemyManager.VAR_RESULT,
	"$RES2": EnemyManager.VAR_RESULT2,
	"$MAXHP": EnemyManager.VAR_MAX_HP,
	"$TASK": EnemyManager.VAR_TASK,
	"$LIVES": EnemyManager.VAR_LIVES,
	"$BOMBS": EnemyManager.VAR_BOMBS,
	"$POWER": EnemyManager.VAR_POWER,
	"$GRAZE": EnemyManager.VAR_GRAZE,
	"$FOCUS": EnemyManager.VAR_FOCUS,
	"$BOMBING": EnemyManager.VAR_BOMBING,
	"$SAYING": EnemyManager.VAR_SAYING,
	"$SCORE": EnemyManager.VAR_SCORE,
	"$ANSWER": EnemyManager.VAR_ANSWER,
	"$GROUND": EnemyManager.VAR_GROUND,
	"$PSPEED": EnemyManager.VAR_PSPEED,
	"$INY": EnemyManager.VAR_INY,
	"$INX": EnemyManager.VAR_INX,
	"$MAPH": EnemyManager.VAR_MAPH,
	"$MAPW": EnemyManager.VAR_MAPW,
	"$CAMY": EnemyManager.VAR_CAMY,
	"$CAMX": EnemyManager.VAR_CAMX,
	"$SKIPPING": EnemyManager.VAR_SKIPPING,
	"$STAGE": EnemyManager.VAR_STAGE,
	"$TEAM": EnemyManager.VAR_TEAM,
	"$INTEAM": EnemyManager.VAR_IN_TEAM,
	"$WAITING": EnemyManager.VAR_WAITING,
	"$SHARED": EnemyManager.VAR_SHARED,
}

# ---------------------------------------------------------------------------
# Compiled layout of one instruction:
#   opcode | (argument kinds << 8), then one int per argument (maximum count),
#   then hidden values for a few instructions:
#     REP: address after the matching END, 1 if it loops forever
#     CAL, CAK: number of parameters given
#   Argument kinds take 2 bits each (argument i at bits 2i): ARG_CONST (the
#   int is the value), ARG_VAR (a variable slot), ARG_EXPR (an offset in exprs).
#   CRD compiles to: opcode | kinds, FRAMES, index of the name in `strings`.
#   Labels compile to the address of the instruction after the label.
# ---------------------------------------------------------------------------

# Argument kinds: value, variable or expression
const ARG_CONST := 0
const ARG_VAR := 1
const ARG_EXPR := 2

# Expression bytecode
enum Expr {
	E_CONST, E_VAR, E_ADD, E_SUB, E_MUL, E_DIV, E_MOD, E_NEG, E_NOT,
	E_EQ, E_NE, E_LT, E_LE, E_GT, E_GE, E_AND, E_OR, E_FN,
	E_ITEM,   # then the list: how many values, the values
}

# Functions usable in expressions: name -> [number, argument count]
const FUNCTIONS := {
	"abs": [0, 1], "min": [1, 2], "max": [2, 2], "clamp": [3, 3], "rand": [4, 2],
	"sin": [5, 2], "cos": [6, 2], "angle": [7, 2], "dist": [8, 2], "px": [9, 1], "deg": [10, 1],
	"pick": [11, 3],
	# Another enemy, by its number ($NEW)
	"enemy_x": [12, 1], "enemy_y": [13, 1], "enemy_hp": [14, 1], "enemy_alive": [15, 1],
	"enemy_moving": [16, 1], "enemy_age": [17, 1], "enemy_var": [18, 2],
	"task_running": [19, 1],
	# A laser, by its number ($LASER)
	"laser_x": [20, 1], "laser_y": [21, 1], "laser_angle": [22, 1], "laser_tip_x": [23, 1], "laser_tip_y": [24, 1],
	"laser_alive": [25, 1], "laser_on": [26, 1],
	"sqrt": [27, 1], "ease": [28, 2], "lerp": [29, 3],
	# A list, by its number (ARA...)
	"list_get": [30, 2], "list_size": [31, 1], "list_alive": [32, 2],
	"got_message": [33, 1],
	"nearest_enemy": [34, 3],
	"next_enemy": [35, 2],
	"count_enemies": [36, 1],
	"count_bullets": [37, 3],
	"beat_time": [38, 1],
	"to_beat": [39, 1],
	"is_pressed": [40, 1],
	"is_held": [41, 1],
	"rule": [42, 1],
	"kept": [43, 2],
	"other_bullet": [44, 1],
	"enemy_class": [45, 1], "entity_angle": [46, 1], "entity_speed": [47, 1], "on_ground": [48, 1], "is_moving": [49, 1],
	"team_boss": [50, 2],
}
const FN_RAND := 4
const FN_ENEMY := 12   # from here on: only for enemies

# Operators and their priority
const BINARY_OPS := {
	"||": [1, Expr.E_OR], "&&": [2, Expr.E_AND],
	"==": [3, Expr.E_EQ], "!=": [3, Expr.E_NE],
	"<": [4, Expr.E_LT], "<=": [4, Expr.E_LE], ">": [4, Expr.E_GT], ">=": [4, Expr.E_GE],
	"+": [5, Expr.E_ADD], "-": [5, Expr.E_SUB],
	"*": [6, Expr.E_MUL], "/": [6, Expr.E_DIV], "%": [6, Expr.E_MOD],
}

const ASSIGN_OPS := { "=": "", "+=": "+", "-=": "-", "*=": "*", "/=": "/", "%=": "%" }

# Slot of a variable name
static func var_slot(code: String) -> int:
	if BUILTIN_VARS.has(code):
		return BUILTIN_VARS[code]
	var slot_text := code.substr(1)
	if slot_text.is_valid_int() and slot_text.to_int() >= 0 and slot_text.to_int() < EnemyManager.VAR_COUNT:
		locals_used = maxi(locals_used, slot_text.to_int() + 1 - EnemyManager.SHARED_VARS)
		return slot_text.to_int()
	return -1

# Value of a name (RED, ORB...)
static func name_value(code: String) -> int:
	for table in NAME_TABLES:
		if table.has(code):
			return table[code]
	return AssetList.find_number(code)   # the project's own sounds, music and art

# ---------------------------------------------------------------------------
# Expressions
# ---------------------------------------------------------------------------

# Splits an expression into tokens
static func tokenize(text: String, error: Array) -> PackedStringArray:
	var tokens := PackedStringArray()
	var i := 0
	while i < text.length():
		var c := text[i]
		if c == " " or c == "\t":
			i += 1
			continue
		var start := i
		if c.is_valid_int() or c == "$" or c == "_" or (c.to_upper() != c.to_lower()):
			i += 1
			while i < text.length() and (text[i].is_valid_int() or text[i] == "_" or text[i].to_upper() != text[i].to_lower()):
				i += 1
			tokens.append(text.substr(start, i - start))
			continue
		var two := text.substr(i, 2)
		if two in ["==", "!=", "<=", ">=", "&&", "||"]:
			tokens.append(two)
			i += 2
			continue
		if c in ["+", "-", "*", "/", "%", "<", ">", "!", "(", ")", ","]:
			tokens.append(c)
			i += 1
			continue
		error.append("unexpected '%s'" % c)
		return PackedStringArray()
	return tokens

# Compiles an expression. Other script languages (PlayerScript) pass their own
# variables (name -> slot) and names (name -> value) instead of the enemy
# ones, and can forbid rand (no random numbers there)
static func compile_expr(text: String, error: Array, vars := {}, names := {}, no_rand := false) -> PackedInt32Array:
	var tokens := tokenize(text, error)
	if not error.is_empty():
		return PackedInt32Array()
	if tokens.is_empty():
		error.append("empty expression")
		return PackedInt32Array()
	var state := { "pos": 0, "tokens": tokens, "code": PackedInt32Array(), "vars": vars, "names": names, "no_rand": no_rand }
	parse_binary(state, 1, error)
	if error.is_empty() and state.pos < tokens.size():
		error.append("unexpected '%s'" % tokens[state.pos])
	return state.code if error.is_empty() else PackedInt32Array()

# Current token
static func peek(state: Dictionary) -> String:
	return state.tokens[state.pos] if state.pos < state.tokens.size() else ""

# Compiles binary operators by priority
static func parse_binary(state: Dictionary, min_level: int, error: Array) -> void:
	parse_unary(state, error)
	while error.is_empty():
		var op := peek(state)
		if not BINARY_OPS.has(op) or BINARY_OPS[op][0] < min_level:
			return
		state.pos += 1
		parse_binary(state, BINARY_OPS[op][0] + 1, error)
		state.code.append(BINARY_OPS[op][1])

# Compiles - and !
static func parse_unary(state: Dictionary, error: Array) -> void:
	var token := peek(state)
	if token == "-" or token == "!":
		state.pos += 1
		parse_unary(state, error)
		state.code.append(Expr.E_NEG if token == "-" else Expr.E_NOT)
		return
	if token == "+":
		state.pos += 1
		parse_unary(state, error)
		return
	parse_primary(state, error)

# Compiles a number, variable, name, function or ( )
static func parse_primary(state: Dictionary, error: Array) -> void:
	var token := peek(state)
	if token == "":
		error.append("expression ends too early")
		return
	state.pos += 1
	if token == "(":
		parse_binary(state, 1, error)
		if error.is_empty() and peek(state) != ")":
			error.append("missing ')'")
			return
		state.pos += 1
	elif token.is_valid_int():
		state.code.append_array([Expr.E_CONST, token.to_int()])
	elif token.begins_with("$"):
		var slot: int = var_slot(token) if state.vars.is_empty() else state.vars.get(token, -1)
		if slot == -1:
			error.append("invalid variable '%s'" % token)
			return
		state.code.append_array([Expr.E_VAR, slot])
	elif token == "item":
		parse_item(state, error)
	elif FUNCTIONS.has(token):
		var fn: Array = FUNCTIONS[token]
		if state.no_rand and (fn[0] == FN_RAND or fn[0] >= FN_ENEMY):
			error.append("%s isn't available here" % token)
			return
		if peek(state) != "(":
			error.append("%s needs parentheses: %s(...)" % [token, token])
			return
		state.pos += 1
		for a in fn[1]:
			if a > 0:
				if peek(state) != ",":
					error.append("%s takes %d values" % [token, fn[1]])
					return
				state.pos += 1
			parse_binary(state, 1, error)
			if not error.is_empty():
				return
		if peek(state) != ")":
			error.append("%s takes %d values" % [token, fn[1]])
			return
		state.pos += 1
		state.code.append_array([Expr.E_FN, fn[0]])
	else:
		var value: int = name_value(token) if state.names.is_empty() else state.names.get(token, -1)
		if value == -1:
			error.append("unknown name '%s'%s" % [token, ": it is now called %s" % RENAMED[token] if RENAMED.has(token) else ""])
			return
		state.code.append_array([Expr.E_CONST, value])

# Compiles item(n, v0, v1, ...): n, then E_ITEM and the list itself
static func parse_item(state: Dictionary, error: Array) -> void:
	if peek(state) != "(":
		error.append("item needs parentheses: item(n, v0, v1, ...)")
		return
	state.pos += 1
	parse_binary(state, 1, error)
	var values := PackedInt32Array()
	var code: PackedInt32Array = state.code
	while error.is_empty() and peek(state) == ",":
		state.pos += 1
		state.code = PackedInt32Array()
		parse_binary(state, 1, error)
		var folded := fold(state.code) if error.is_empty() else [false]
		if folded[0]:
			values.append(folded[1])
		elif error.is_empty():
			error.append("the values of item(...) can't change during the game")
	state.code = code
	if not error.is_empty():
		return
	if peek(state) != ")" or values.is_empty():
		error.append("item takes a number and a list of values: item(n, v0, v1, ...)")
		return
	state.pos += 1
	state.code.append_array([Expr.E_ITEM, values.size()])
	state.code.append_array(values)

# Evaluates code that only uses constants and simple functions, at load time.
# Returns [true, value], or [false] if it needs the game (variables, rand, sin...).
@warning_ignore("integer_division")
# Computes constant expressions at load time
static func fold(code: PackedInt32Array) -> Array:
	var stack: Array[int] = []
	var i := 0
	while i < code.size():
		var op := code[i]
		match op:
			Expr.E_CONST:
				stack.append(code[i + 1])
				i += 2
				continue
			Expr.E_VAR:
				return [false]
			Expr.E_FN:
				var fn := code[i + 1]
				if fn == FUNCTIONS.abs[0]:
					stack.append(absi(stack.pop_back()))
				elif fn == FUNCTIONS.px[0]:
					stack.append(stack.pop_back() * GameBoard.UNIT)
				elif fn == FUNCTIONS.deg[0]:
					stack.append(stack.pop_back() * GameBoard.ANGLE_UNIT / 360)
				elif fn == FUNCTIONS.min[0] or fn == FUNCTIONS.max[0]:
					var b: int = stack.pop_back()
					var a: int = stack.pop_back()
					stack.append(mini(a, b) if fn == FUNCTIONS.min[0] else maxi(a, b))
				elif fn == FUNCTIONS.clamp[0]:
					var high: int = stack.pop_back()
					var low: int = stack.pop_back()
					stack.append(clampi(stack.pop_back(), low, high))
				else:
					return [false]
				i += 2
				continue
			Expr.E_ITEM:
				stack.append(code[i + 2 + posmod(stack.pop_back(), code[i + 1])])
				i += 2 + code[i + 1]
				continue
			Expr.E_NEG:
				stack.append(-stack.pop_back())
			Expr.E_NOT:
				stack.append(int(stack.pop_back() == 0))
			_:
				var b: int = stack.pop_back()
				var a: int = stack.pop_back()
				stack.append(apply_binary(op, a, b))
		i += 1
	return [true, stack[0]]

# The binary operators, shared with the VM
@warning_ignore("integer_division")
# Binary operators (shared with the VM)
static func apply_binary(op: int, a: int, b: int) -> int:
	match op:
		Expr.E_ADD: return a + b
		Expr.E_SUB: return a - b
		Expr.E_MUL: return a * b
		Expr.E_DIV: return a / b if b != 0 else 0
		Expr.E_MOD: return posmod(a, b) if b != 0 else 0
		Expr.E_EQ: return int(a == b)
		Expr.E_NE: return int(a != b)
		Expr.E_LT: return int(a < b)
		Expr.E_LE: return int(a <= b)
		Expr.E_GT: return int(a > b)
		Expr.E_GE: return int(a >= b)
		Expr.E_AND: return int(a != 0 and b != 0)
		Expr.E_OR: return int(a != 0 or b != 0)
	return 0

# Compiles one argument
static func compile_arg(code: String, error: Array) -> Array:
	# Fast paths: a plain number, variable or name
	if code.is_valid_int():
		return [ARG_CONST, code.to_int()]
	if code.begins_with("$") and var_slot(code) != -1:
		return [ARG_VAR, var_slot(code)]
	if name_value(code) != -1:
		return [ARG_CONST, name_value(code)]
	var expr_code := compile_expr(code, error)
	if not error.is_empty():
		return []
	var folded := fold(expr_code)
	if folded[0]:
		return [ARG_CONST, folded[1]]
	var offset := exprs.size()
	exprs.append(expr_code.size())
	exprs.append_array(expr_code)
	return [ARG_EXPR, offset]

# Splits a line into words, keeping ( ) together
static func split_words(line: String) -> PackedStringArray:
	var words := PackedStringArray()
	var depth := 0
	var current := ""
	for c in line:
		if (c == " " or c == "\t") and depth == 0:
			if current != "":
				words.append(current)
				current = ""
			continue
		if c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		current += c
	if current != "":
		words.append(current)
	return words

# ---------------------------------------------------------------------------
# Points: typing shortcuts for X Y pairs. An argument that is a point becomes
# two arguments (its x, its y) before compiling, so the VM never sees them:
#   (X, Y)             a pair:  MOV ($CX, px(100)) 60
#   @ME @PLAYER ...    named points (POINTS below)
#   polar(ANGLE, LEN)  LEN away at ANGLE: (cos(ANGLE, LEN), sin(ANGLE, LEN))
# They add up: (@CENTER + polar($10, px(80))). A plain number in a point
# expression applies to both coordinates. A point must land on the X of an
# X Y pair in the instruction's signature (X Y, X1 Y1, CX CY...).
# ---------------------------------------------------------------------------

# Named points: x and y
const POINTS := {
	"@ME": ["$X", "$Y"],           # this enemy (an event's bullet)
	"@PLAYER": ["$PX", "$PY"],
	"@CENTER": ["$CX", "$CY"],     # the field's center
	"@PARENT": ["$PARX", "$PARY"], # a slave's master
}

# words with every point argument made into two; reports into error (and
# stops) when a point is wrong or doesn't land on an X Y pair
static func expand_points(words: PackedStringArray, arg_names: PackedStringArray, error: Array) -> PackedStringArray:
	var out := PackedStringArray([words[0]])
	for k in range(1, words.size()):
		var parts := split_point(words[k], error)
		if not error.is_empty():
			return out
		if parts.is_empty():
			out.append(words[k])
			continue
		var at := out.size() - 1   # the argument this point starts at
		if at + 1 >= arg_names.size() or not is_pair(arg_names[at], arg_names[at + 1]):
			error.append("'%s' is a point, but argument %d (%s) isn't the X of an X Y pair" % [words[k], at + 1, arg_names[at] if at < arg_names.size() else "none"])
			return out
		out.append(parts[0])
		out.append(parts[1])
	return out

# True if two argument names are an X and its Y (X Y, X1 Y1, CX CY...)
static func is_pair(a: String, b: String) -> bool:
	var x := a.rfind("X")
	return x != -1 and b == a.left(x) + "Y" + a.substr(x + 1)

# A point argument as [x text, y text], or [] if it isn't a point
static func split_point(text: String, error: Array) -> PackedStringArray:
	var x := ""
	var y := ""
	var is_point := false
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == "@":
			var j := i + 1
			while j < n and is_word_char(text[j]):
				j += 1
			var name := text.substr(i, j - i)
			if not POINTS.has(name):
				error.append("unknown point '%s' (there are %s)" % [name, " ".join(POINTS.keys())])
				return PackedStringArray()
			x += POINTS[name][0]
			y += POINTS[name][1]
			is_point = true
			i = j
		elif is_word_char(c):
			var j := i
			while j < n and is_word_char(text[j]):
				j += 1
			var word := text.substr(i, j - i)
			if j < n and text[j] == "(":
				var close := find_close(text, j)
				if close == -1:
					error.append("missing ) in '%s'" % text)
					return PackedStringArray()
				var inner := text.substr(j + 1, close - j - 1)
				if word == "polar":
					var args := split_commas(inner)
					if args.size() != 2:
						error.append("polar takes an angle and a length: polar(ANGLE, LENGTH)")
						return PackedStringArray()
					x += "cos(%s, %s)" % [args[0], args[1]]
					y += "sin(%s, %s)" % [args[0], args[1]]
					is_point = true
				else:
					x += text.substr(i, close - i + 1)   # a function: the same in both
					y += text.substr(i, close - i + 1)
				i = close + 1
			else:
				x += word
				y += word
				i = j
		elif c == "(":
			var close := find_close(text, i)
			if close == -1:
				error.append("missing ) in '%s'" % text)
				return PackedStringArray()
			var inner := text.substr(i + 1, close - i - 1)
			var parts := split_commas(inner)
			if parts.size() == 2:
				x += "(" + parts[0] + ")"
				y += "(" + parts[1] + ")"
				is_point = true
			elif parts.size() == 1:
				var nested := split_point(inner, error)
				if not error.is_empty():
					return PackedStringArray()
				x += "(" + (nested[0] if not nested.is_empty() else inner) + ")"
				y += "(" + (nested[1] if not nested.is_empty() else inner) + ")"
				is_point = is_point or not nested.is_empty()
			else:
				error.append("a point has two parts: (X, Y), got '%s'" % text)
				return PackedStringArray()
			i = close + 1
		else:
			x += c
			y += c
			i += 1
	return PackedStringArray([x, y]) if is_point else PackedStringArray()

# A letter, digit or _
static func is_word_char(c: String) -> bool:
	return c == "_" or (c >= "A" and c <= "Z") or (c >= "a" and c <= "z") or (c >= "0" and c <= "9")

# Index of the ) closing the ( at open, or -1
static func find_close(text: String, open: int) -> int:
	var depth := 0
	for k in range(open, text.length()):
		if text[k] == "(":
			depth += 1
		elif text[k] == ")":
			depth -= 1
			if depth == 0:
				return k
	return -1

# text split at its top-level commas (not inside parentheses), trimmed
static func split_commas(text: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var current := ""
	for c in text:
		if c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		elif c == "," and depth == 0:
			parts.append(current.strip_edges())
			current = ""
			continue
		current += c
	parts.append(current.strip_edges())
	return parts

# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------

# Forgets every loaded script
static func clear() -> void:
	scripts.clear()
	strings.clear()
	texts.clear()
	made_from.clear()
	exprs.clear()
	script_labels.clear()
	script_paths.clear()
	script_locals.clear()
	loaded_paths.clear()
	loading_paths.clear()

# What a script is, whatever its number: its path ("" for none)
static func script_key(id: int) -> String:
	return script_paths[id] if id >= 0 else ""

# The same for a script and where it starts, packed in an int
static func packed_key(packed: int) -> String:
	@warning_ignore("integer_division")
	return "%s:%d" % [script_key(packed / SCRIPT_SHIFT), packed % SCRIPT_SHIFT] if packed >= 0 else ""

# Path of a USE file
static func resolve_path(from_file: String, name: String) -> String:
	if name.begins_with("res://") or name.begins_with("user://") or name.is_absolute_path():
		return name.simplify_path()
	return (from_file.get_base_dir() + "/" + name).simplify_path()

# Test for a script file: ECL (.txt) or the class language (.ir5f)
static func is_script_file(file_name: String) -> bool:
	return file_name.get_extension() in ["txt", "ir5f"]

# Loads and compiles a script file (once). "res://ecl/packs/petals#Flower": one
# pattern of a pack, over and over
static func load_ecl(path: String) -> int:
	path = ScriptFolder.find(path).simplify_path()   # next to the exe, in an exported game
	if loaded_paths.has(path):
		return loaded_paths[path]
	if loading_paths.has(path):
		push_error("ECL: %s uses itself (USE loop)" % path)
		return -1
	if path.contains("#"):
		var pack := path.get_slice("#", 0).get_file()
		var reader := StgCompiler.new()
		var number := -1
		if reader.compile(path, "use pack \"%s\";" % pack, "%s__%s" % [StgCompiler.pack_info(pack).get("name", ""), path.get_slice("#", 1)]):
			number = compile_file(path, reader.ecl_text(), reader.ecl_lines)
			loaded_paths[path] = number
		return number
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ECL: cannot open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return -1
	loading_paths[path] = true
	var text := file.get_as_text()
	var id := -1
	if path.get_extension() == "ir5f":
		# The class language: translated to ECL first (see StgCompiler)
		var compiler := StgCompiler.new()
		if compiler.compile(path, text):
			id = compile_file(path, compiler.ecl_text(), compiler.ecl_lines)
	else:
		id = compile_file(path, text)
	loading_paths.erase(path)
	if id != -1:
		loaded_paths[path] = id
	return id

# Compiles ECL text. line_map (.ir5f files): the source line of each ECL line,
# so errors point at the .ir5f file
static func compile_file(path: String, text: String, line_map := PackedInt32Array()) -> int:
	var uses: Dictionary = {}  # USE name -> script ID
	locals_used = 0

	var code_array: PackedInt32Array
	var labels: Dictionary = {}
	# Labels used before they're defined, filled at the end
	var holes: Array = []
	var open_loops: Array = []  # { "pos": hidden end slot, "line": line number }
	var had_errors := false
	var line_count := 0
	var line_index := 0

	for raw_line in text.split("\n"):
		line_index += 1
		line_count = line_index if line_map.is_empty() else line_map[mini(line_index, line_map.size()) - 1]
		var line := raw_line
		var comment := line.find("#")
		if comment != -1:
			line = line.left(comment)
		line = line.strip_edges()
		if line.is_empty():
			continue
		var where := "ECL %s:%d: " % [path, line_count]

		# Label
		if line.ends_with(":") and not " " in line:
			var label_name := line.left(-1)
			if labels.has(label_name):
				push_error(where + "duplicate label '%s'" % label_name)
				had_errors = true
			else:
				labels[label_name] = code_array.size()
			continue

		var words := split_words(line)

		# USE name file: load another script, for ESP / EBS
		if words[0] == "USE":
			if words.size() < 3:
				push_error(where + "USE needs a name and a file: USE fairy \"fairies.txt\"")
				had_errors = true
				continue
			var use_name: String = words[1]
			var file_name := line.substr(line.find(use_name, 3) + use_name.length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
			var before := locals_used
			var used := load_ecl(resolve_path(path, file_name))
			locals_used = before
			if used == -1:
				push_error(where + "could not load '%s'" % file_name)
				had_errors = true
				continue
			uses[use_name] = used
			continue

		# Assignment: $A = expression, $A += expression... (spaces allowed)
		if words.size() >= 3 and words[0].begins_with("$") and ASSIGN_OPS.has(words[1]):
			var dest := var_slot(words[0])
			if dest == -1 or dest >= EnemyManager.VAR_COUNT:
				push_error(where + "can only assign to $0-$%d, got '%s'" % [EnemyManager.VAR_COUNT - 1, words[0]])
				had_errors = true
				continue
			var right := line.substr(line.find(words[1], words[0].length()) + words[1].length()).strip_edges()
			if ASSIGN_OPS[words[1]] != "":
				right = "%s %s (%s)" % [words[0], ASSIGN_OPS[words[1]], right]
			var error := []
			var compiled := compile_arg(right, error)
			if not error.is_empty():
				push_error(where + "%s" % error[0])
				had_errors = true
				continue
			code_array.append(Opcodes.SET | (compiled[0] << (8 + 2)))
			code_array.append(dest)
			code_array.append(compiled[1])
			continue

		# TXT NUMBER | "text": not an instruction, what a number kept in a variable says
		if words[0] == "TXT":
			var bar := line.find(" | ")
			if bar == -1 or words.size() < 2 or not words[1].is_valid_int():
				push_error(where + "write it TXT 123 | \"text\"")
				had_errors = true
				continue
			texts[words[1].to_int()] = line.substr(bar + 3).strip_edges().trim_prefix("\"").trim_suffix("\"")
			continue

		var opcode_name: String = words[0]
		if not Opcodes.has(opcode_name):
			if RENAMED.has(opcode_name):
				push_error(where + "%s is now called %s" % [opcode_name, RENAMED[opcode_name]])
			elif REMOVED.has(opcode_name):
				push_error(where + "%s was removed, write: %s" % [opcode_name, REMOVED[opcode_name]])
			elif REMOVED_OLD.has(opcode_name):
				push_error(where + "%s was removed, write: %s" % [opcode_name, REMOVED_OLD[opcode_name]])
			else:
				push_error(where + "unknown instruction '%s'" % opcode_name)
			had_errors = true
			continue

		# CRD FRAMES Name of the card: everything after FRAMES is the name
		if opcode_name == "CRD":
			if words.size() < 3:
				push_error(where + "CRD needs a duration and a name: CRD 3600 Sign \"Name\"")
				had_errors = true
				continue
			var frames_code: String = words[1]
			var name_start := line.find(frames_code, line.find("CRD") + 3) + frames_code.length()
			var error := []
			var compiled := compile_arg(frames_code, error)
			if not error.is_empty():
				push_error(where + "CRD duration: %s" % error[0])
				had_errors = true
				continue
			strings.append(line.substr(name_start).strip_edges())
			code_array.append(Opcodes.CRD | (compiled[0] << 8))
			code_array.append(compiled[1])
			code_array.append(strings.size() - 1)
			continue

		# ENA Name of the boss: the whole rest of the line is a text
		if opcode_name in REST_IS_TEXT:
			if words.size() < 2:
				push_error(where + "%s needs a text: %s The text" % [opcode_name, opcode_name])
				had_errors = true
				continue
			strings.append(line.substr(line.find(opcode_name) + 3).strip_edges())
			code_array.append(Opcodes[opcode_name])
			code_array.append(strings.size() - 1)
			continue

		# PRT V0 V1 V2 V3 | text: the text goes in the strings
		var print_text := ""
		if opcode_name == "PRT":
			var bar := (line + " ").find(" | ")
			print_text = line.substr(bar + 3)
			words = split_words(line.left(bar))
			while words.size() <= EclActions.PRINT_VALUES:
				words.append("0")
			words.append(str(strings.size()))
			strings.append(print_text)

		# DSY WHO FACE TIME X Y | "text"
		if opcode_name in TEXT_AFTER_BAR:
			var bar := line.find(" | ")
			if bar == -1:
				push_error(where + "%s needs a text: %s ... | \"text\"" % [opcode_name, opcode_name])
				had_errors = true
				continue
			words = split_words(line.left(bar))
			words.append(str(strings.size()))
			strings.append(line.substr(bar + 3).strip_edges().trim_prefix("\"").trim_suffix("\""))

		# Points: (X, Y), @ME, polar(...) become two arguments
		var point_error := []
		words = expand_points(words, ECLInstructions.ARG_NAMES[opcode_name], point_error)
		if not point_error.is_empty():
			push_error(where + point_error[0])
			had_errors = true
			continue

		var given := words.size() - 1
		var limits: Array = ECLInstructions.ARG_COUNT[opcode_name]
		if given < limits[0] or given > limits[1]:
			var expected := str(limits[0]) if limits[0] == limits[1] else "%d to %d" % [limits[0], limits[1]]
			push_error(where + "%s takes %s arguments, got %d" % [opcode_name, expected, given])
			had_errors = true
			continue

		var label_arg: int = ECLInstructions.LABEL_ARG.get(opcode_name, -1)
		var dest_count: int = ECLInstructions.DEST_ARGS.get(opcode_name, 0)
		var defaults: Dictionary = ECLInstructions.DEFAULTS.get(opcode_name, {})
		var opcode_pos := code_array.size()
		code_array.append(Opcodes[opcode_name])
		var kinds := 0

		for arg_index in limits[1]:
			if arg_index >= given:
				code_array.append(defaults.get(arg_index, 0))
				continue
			var code: String = words[arg_index + 1]

			if arg_index == label_arg:
				holes.append({ "pos": code_array.size(), "label": code, "line": line_count })
				code_array.append(-1)
				continue

			if arg_index == ECLInstructions.SCRIPT_ARG.get(opcode_name, -1):
				# NAME (a USE, from its start), NAME.label, or a label of this file
				var dot := code.find(".")
				var use_name := code if dot == -1 else code.left(dot)
				if uses.has(use_name):
					var used: int = uses[use_name]
					var start := 0
					if dot != -1:
						var entry := code.substr(dot + 1)
						if not script_labels[used].has(entry):
							push_error(where + "'%s' has no label '%s'" % [use_name, entry])
							had_errors = true
						start = script_labels[used].get(entry, 0)
					code_array.append(used * SCRIPT_SHIFT + start)
				elif dot != -1:
					push_error(where + "unknown script '%s' (declare it with USE)" % use_name)
					had_errors = true
					code_array.append(0)
				else:
					holes.append({ "pos": code_array.size(), "label": code, "line": line_count, "self": true })
					code_array.append(-1)
				continue

			if arg_index < dest_count:
				var dest := var_slot(code) if code.begins_with("$") else -1
				if dest == -1 or dest >= EnemyManager.VAR_COUNT:
					push_error(where + "%s must write to $0-$%d, got '%s'" % [opcode_name, EnemyManager.VAR_COUNT - 1, code])
					had_errors = true
					dest = 0
				code_array.append(dest)
				continue

			var error := []
			var compiled := compile_arg(code, error)
			if not error.is_empty():
				push_error(where + "argument %d of %s ('%s'): %s" % [arg_index + 1, opcode_name, code, error[0]])
				had_errors = true
				code_array.append(0)
				continue
			code_array.append(compiled[1])
			kinds |= compiled[0] << (2 * arg_index)

		code_array[opcode_pos] |= kinds << 8

		# Hidden values
		match opcode_name:
			"REP":
				open_loops.append({ "pos": code_array.size(), "line": line_count })
				code_array.append(-1)                      # patched by the matching END
				code_array.append(1 if given == 0 else 0)  # no count = forever
			"END":
				if open_loops.is_empty():
					push_error(where + "END without REP")
					had_errors = true
				else:
					code_array[open_loops.pop_back().pos] = code_array.size()
			"CAL":
				code_array.append(given - 1)
			"CAK":
				code_array.append(given - 2)
				locals_used = maxi(locals_used, words[1].to_int() + given - 2)

	for loop in open_loops:
		push_error("ECL %s:%d: REP is never closed with END" % [path, loop.line])
		had_errors = true

	var self_id := scripts.size()   # the ID this script will get
	for hole in holes:
		if labels.has(hole.label):
			code_array[hole.pos] = labels[hole.label] + (self_id * SCRIPT_SHIFT if hole.has("self") else 0)
		elif hole.has("self"):
			push_error("ECL %s:%d: '%s' is neither a USE name nor a label" % [path, hole.line, hole.label])
			had_errors = true
		else:
			push_error("ECL %s:%d: unknown label '%s'" % [path, hole.line, hole.label])
			had_errors = true

	if had_errors:
		return -1
	scripts.append(code_array)
	script_labels.append(labels)
	script_paths.append(ScriptFolder.built_in(path))
	script_locals.append(clampi(locals_used, maxi(EnemyManager.EVENT_VARS, EnemyManager.THREAD_PARAMS), EnemyManager.LOCAL_VARS))
	return scripts.size() - 1
