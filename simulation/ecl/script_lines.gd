extends RefCounted
class_name ScriptLines

# ---------------------------------------------------------------------------
# Where the instructions of a compiled script come from: the file, the line and
# the method of each one, for the errors found while playing (ScriptReport).
# Filled in by ECLParser and PlayerScript. For an .ir5f script, StgCompiler
# says which lines its ECL comes from (StgCompiler.source_lines).
# ---------------------------------------------------------------------------

var is_stg := false                 # an .ir5f script: the errors are in its words, not in ECL's
var files := PackedStringArray()    # a line number says which one it's in (StgCompiler.LINES_PER_FILE)
var ecl_lines := PackedInt32Array() # the .ir5f line of each line of ECL
var places: Array = []              # [first line, last line, "Class, method"], a class before its methods
var starts := PackedInt32Array()    # the address where each line of code starts...
var lines := PackedInt32Array()     # ...and its number

# The number of a line of ECL (from 1), in the file it comes from
func line_of(ecl_line: int) -> int:
	return ecl_line if ecl_lines.is_empty() else ecl_lines[mini(ecl_line, ecl_lines.size()) - 1]

# What comes next at this address is from this line
func add(address: int, line: int) -> void:
	if not starts.is_empty() and starts[-1] == address:   # the line before wrote nothing
		lines[-1] = line
		return
	starts.append(address)
	lines.append(line)

# The line of the instruction at an address, or whose arguments are there
func line_at(address: int) -> int:
	var k := starts.bsearch(address, false) - 1
	return lines[k] if k >= 0 else 0

# "file:line", or the file alone for what the compiler added itself (line 0)
@warning_ignore("integer_division")
func written(line: int) -> String:
	var number := line % StgCompiler.LINES_PER_FILE
	var file := files[line / StgCompiler.LINES_PER_FILE]
	return file if number == 0 else "%s:%d" % [file, number]

# The class and the method around a line, "" for none
func method_at(line: int) -> String:
	var found := ""
	for place in places:
		if line >= place[0] and line <= place[1]:
			found = place[2]
	return found
