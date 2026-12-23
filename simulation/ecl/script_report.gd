extends RefCounted
class_name ScriptReport

# ---------------------------------------------------------------------------
# Every mistake of a script found while playing is reported here, with where
# it is: the file, the line, and the class and the method.
#
#   STG res://ecl/cards/my_card.ir5f:42: division by zero: the result is 0 (Clockwork, throw_knives)
#
# error() can be called from anywhere: EclVM says which instruction is running.
# The same message is only sent to Godot once; `counts` has how many times it
# came. None of this is game state.
# ---------------------------------------------------------------------------

static var counts := {}     # message -> how many times
static var total := 0       # of all of them (it changed: something new to show)

# Whose instructions are running, null between them (set around EclVM.run_thread)
static var vm: EclVM = null
static var curve_script := -1   # the script of the curve being computed (EclVM.shape_points)

# Reports a mistake at the instruction that's running, if there's one.
# message: in ECL's words. in_stg: in the words of .ir5f, if they're different
static func error(message: String, in_stg := "") -> void:
	var id := running_script()
	if id == -1:
		send("ECL: " + message)
	else:
		error_at(id, vm.t_pointer[vm.cur], message, in_stg)

# The script of what's running, -1 for none
@warning_ignore("integer_division")
static func running_script() -> int:
	if vm == null:
		return -1
	return curve_script if vm.cur == EnemyState.CURVE_THREAD else vm.scripts[vm.cur / EnemyState.MAX_THREADS]

# The same at an address of a script
static func error_at(id: int, address: int, message: String, in_stg := "") -> void:
	var source: ScriptLines = ECLScripts.script_lines[id]
	error_on(source, source.line_at(address), message, in_stg, find_label(id, address))

# The same on a line. method: where it is, for a script with no classes
static func error_on(source: ScriptLines, line: int, message: String, in_stg := "", method := "") -> void:
	if source.is_stg:
		method = source.method_at(line)
	send("%s %s: %s%s" % ["STG" if source.is_stg else "ECL", source.written(line),
			in_stg if source.is_stg and in_stg != "" else message, "" if method == "" else " (%s)" % method])

# The last label before an address, "" for none
static func find_label(id: int, address: int) -> String:
	var labels: Dictionary = ECLScripts.script_labels[id]
	var found := ""
	for label in labels:
		if labels[label] <= address and (found == "" or labels[label] >= labels[found]):
			found = label
	return found

static func send(message: String) -> void:
	total += 1
	counts[message] = counts.get(message, 0) + 1
	if counts[message] == 1:
		push_error(message)

# Forgets them: the next one is shown again (the scripts are loaded again)
static func clear() -> void:
	counts.clear()
