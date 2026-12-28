extends RefCounted
class_name ECLExpr

# ---------------------------------------------------------------------------
# Expressions ($AIM - deg(30)): from their text to the code that EclVM and
# PlayerScript run, and the arguments of the instructions of both.
# ---------------------------------------------------------------------------

static var locals_used := 0   # how many of the $32-$63 the script being compiled uses (var_slot)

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
	"$PLANE": EnemyManager.VAR_PLANE,
	"$DECORATION": EnemyManager.VAR_DECORATION,
	"$WEATHER": EnemyManager.VAR_WEATHER,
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
	"clear_group": [51, 2],
	"clear_circle": [52, 5],
	"clear_box": [53, 7],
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
	for table in ECLNames.NAME_TABLES:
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
			error.append("unknown name '%s'%s" % [token, ": it is now called %s" % ECLNames.RENAMED[token] if ECLNames.RENAMED.has(token) else ""])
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
	var offset := ECLScripts.exprs.size()
	ECLScripts.exprs.append(expr_code.size())
	ECLScripts.exprs.append_array(expr_code)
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
