extends RefCounted
# Checks compiled scripts: every instruction exists and is whole, every jump
# leads to one, every variable, text and expression it names is there. Compiled
# code only comes from our compilers: what this finds is a mistake of theirs.
#
#   const CodeCheck := preload("res://tests/code_check.gd")
#   CodeCheck.enemy_problems(id)        a script of ECLScripts
#   CodeCheck.player_problems(script)   a PlayerScript

const Expr := ECLExpr.Expr
const Op := PlayerScript.Op
const HIDDEN := { "REP": 2, "CAL": 1, "CAK": 1 }   # values after the arguments, that the compiler adds
const MASK_ARGS := 12      # the kinds of the arguments: 2 bits each, in the 24 over the opcode

# How many values each function of an expression takes, by its number
static var function_values := make_function_values()
static func make_function_values() -> Dictionary:
	var found := {}
	for name in ECLExpr.FUNCTIONS:
		found[ECLExpr.FUNCTIONS[name][0]] = ECLExpr.FUNCTIONS[name][1]
	return found

# What's wrong in a script of the enemies' side, "" for nothing
static func enemy_problems(id: int) -> String:
	var code := ECLScripts.scripts[id]
	var names := ECLInstructions.Opcodes.keys()
	var starts := {}           # address -> true, for each instruction and the end
	var jumps := []            # [where it is, address, name]
	var pos := 0
	while pos < code.size():
		var opcode := code[pos] & 255
		if opcode >= names.size():
			return "no instruction has the number %d, at %d" % [opcode, pos]
		var name: String = names[opcode]
		var count: int = ECLInstructions.ARG_COUNT[name][1]
		var hidden: int = HIDDEN.get(name, 0)
		if pos + count + hidden >= code.size():
			return "%s is cut, at %d" % [name, pos]
		if count > MASK_ARGS:
			return "%s has too many arguments for their kinds" % name
		starts[pos] = true
		var has_text: bool = name in ECLParser.REST_IS_TEXT or name in ECLParser.TEXT_AFTER_BAR or name in ["CRD", "PRT"]
		for i in count:
			var value := code[pos + 1 + i]
			var kind := (code[pos] >> (8 + 2 * i)) & 3
			var where := "%s at %d, argument %d: " % [name, pos, i + 1]
			if i == ECLInstructions.LABEL_ARG.get(name, -1):
				jumps.append([where, value])
			elif i == ECLInstructions.SCRIPT_ARG.get(name, -1):
				var problem := script_problem(value, id, jumps, where)
				if problem != "":
					return where + problem
			elif i < ECLInstructions.DEST_ARGS.get(name, 0):
				if value < 0 or value >= EnemyState.VAR_COUNT:
					return where + "writes to variable %d" % value
			elif has_text and i == count - 1:
				if value < 0 or value >= ECLScripts.strings.size():
					return where + "there's no text %d" % value
			else:
				var problem := value_problem(kind, value, ECLScripts.exprs, is_enemy_variable, 64)
				if problem != "":
					return where + problem
		if name == "REP":
			jumps.append(["REP at %d, its end: " % pos, code[pos + 1 + count]])
		elif name in ["CAL", "CAK"]:
			var given := code[pos + 1 + count]
			if given < 0 or given > 4:
				return "%s at %d gives %d values" % [name, pos, given]
			if name == "CAK" and (code[pos + 1] < 0 or code[pos + 1] + given > EnemyState.LOCAL_VARS):
				return "CAK at %d shares %d variables and gives %d values" % [pos, code[pos + 1], given]
		pos += 1 + count + hidden
	starts[pos] = true
	return jump_problem(jumps, starts)

# Where the instructions of a script start, and its end: address -> true
static func enemy_starts(id: int) -> Dictionary:
	var code := ECLScripts.scripts[id]
	var names := ECLInstructions.Opcodes.keys()
	var starts := {}
	var pos := 0
	while pos < code.size():
		starts[pos] = true
		var name: String = names[code[pos] & 255]
		pos += 1 + ECLInstructions.ARG_COUNT[name][1] + HIDDEN.get(name, 0)
	starts[pos] = true
	return starts

# The kind and the value of an argument
static func value_problem(kind: int, value: int, exprs: PackedInt32Array, is_variable: Callable, deepest: int) -> String:
	match kind:
		ECLExpr.ARG_CONST:
			return ""
		ECLExpr.ARG_VAR:
			return "" if is_variable.call(value) else "there's no variable %d" % value
		ECLExpr.ARG_EXPR:
			return expr_problem(value, exprs, is_variable, deepest)
	return "an argument of kind %d" % kind

# An expression: what it takes from its stack is there, and one value is left
static func expr_problem(offset: int, exprs: PackedInt32Array, is_variable: Callable, deepest: int) -> String:
	if offset < 0 or offset >= exprs.size():
		return "there's no expression at %d" % offset
	var end := offset + 1 + exprs[offset]
	if end > exprs.size():
		return "the expression at %d is cut" % offset
	var depth := 0
	var i := offset + 1
	while i < end:
		var takes := 2
		var size := 1
		match exprs[i]:
			Expr.E_CONST:
				takes = 0
				size = 2
			Expr.E_VAR:
				takes = 0
				size = 2
				if not is_variable.call(exprs[i + 1]):
					return "there's no variable %d" % exprs[i + 1]
			Expr.E_NEG, Expr.E_NOT:
				takes = 1
			Expr.E_FN:
				size = 2
				if not function_values.has(exprs[i + 1]):
					return "there's no function %d" % exprs[i + 1]
				takes = function_values[exprs[i + 1]]
			Expr.E_ITEM:
				takes = 1
				size = 2 + exprs[i + 1]
				if exprs[i + 1] < 1:
					return "a list of %d values" % exprs[i + 1]
			_:
				if exprs[i] < 0 or exprs[i] >= Expr.size():
					return "there's no operation %d" % exprs[i]
		if takes > depth:
			return "an expression takes %d values and has %d" % [takes, depth]
		depth += 1 - takes
		if depth > deepest:
			return "an expression is too deep: more than %d values at once" % deepest
		i += size
	if i != end:
		return "an expression ends in the middle of an operation"
	return "" if depth == 1 else "an expression leaves %d values" % depth

# A script and an address in one number (ESP, NXT...)
@warning_ignore("integer_division")
static func script_problem(packed: int, id: int, jumps: Array, where: String) -> String:
	var used := packed / ECLScripts.SCRIPT_SHIFT
	if packed < 0 or used >= ECLScripts.scripts.size():
		return "there's no script %d" % used
	if used == id:
		jumps.append([where, packed % ECLScripts.SCRIPT_SHIFT])
	elif packed % ECLScripts.SCRIPT_SHIFT != 0 and not packed % ECLScripts.SCRIPT_SHIFT in ECLScripts.script_labels[used].values():
		return "script %d has nothing at %d" % [used, packed % ECLScripts.SCRIPT_SHIFT]
	return ""

static func jump_problem(jumps: Array, starts: Dictionary) -> String:
	for jump in jumps:
		if not starts.has(jump[1]):
			return jump[0] + "goes to %d, where no instruction starts" % jump[1]
	return ""

static func is_enemy_variable(slot: int) -> bool:
	return (slot >= 0 and slot < EnemyState.VAR_COUNT) or slot in ECLExpr.BUILTIN_VARS.values()

static func is_player_variable(slot: int) -> bool:
	return slot >= 0 and slot < PlayerScript.VAR_COUNT

# The same for a shot type's or a bomb's
static func player_problems(script: PlayerScript) -> String:
	var code := script.code
	var starts := {}
	var jumps := []
	var pos := 0
	while pos < code.size():
		var op := code[pos] & 255
		if op >= Op.size():
			return "no instruction has the number %d, at %d" % [op, pos]
		if pos + PlayerScript.SIZE[op] > code.size():
			return "%s is cut, at %d" % [Op.keys()[op], pos]
		starts[pos] = true
		for i in PlayerScript.ARG_COUNT[op][1]:
			var value := code[pos + 1 + i]
			var where := "%s at %d, argument %d: " % [Op.keys()[op], pos, i + 1]
			if op == Op.JMP and i == 0:
				jumps.append([where, value])
			elif op == Op.SET and i == 0:
				if value < 0 or value >= PlayerScript.LOCAL_VARS:
					return where + "writes to variable %d" % value
			else:
				var problem := value_problem((code[pos] >> (8 + 2 * i)) & 3, value, script.exprs, is_player_variable, 1 << 30)
				if problem != "":
					return where + problem
		if op == Op.REP:
			jumps.append(["REP at %d, its end: " % pos, code[pos + 2]])
		pos += PlayerScript.SIZE[op]
	starts[pos] = true
	if script.end_address != -1:
		jumps.append(["its end label: ", script.end_address])
	return jump_problem(jumps, starts)
