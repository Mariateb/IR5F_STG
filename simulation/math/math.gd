extends RefCounted
class_name Math

# ---------------------------------------------------------------------------
# Integer math for the simulation: no floats, so every machine computes the
# same game bit for bit (replays, rollback netplay).
#   angles     0 to 4095 for a full turn (GameBoard.ANGLE_UNIT), 0 = right,
#              1024 = down (the y axis points down)
#   sin / cos  scaled by 65536 (GameBoard.TRIG_SCALE), read from tables
#   easing     progress 0 to 65536
# The tables are text files next to this script, one integer per line. They
# are read at runtime, not imported: an exported game needs them in its
# export preset's include_filter (simulation/math/*.txt).
# ---------------------------------------------------------------------------

@warning_ignore_start("integer_division")   # integer division is the point here

const RIGHT: int = 0
const DOWN: int = GameBoard.QUARTER_TURN
const LEFT: int = GameBoard.QUARTER_TURN * 2
const UP: int = GameBoard.QUARTER_TURN * 3
const ATAN_SIZE := 1024
const BACK_C1 := 111514   # back easing's overshoot (1.70158 * 65536)
const BACK_C3 := 177050   # (1.70158 + 1) * 65536

const SIN_TABLE_PATH := "res://simulation/math/sin_table.txt"
const ATAN_TABLE_PATH := "res://simulation/math/tan_table.txt"

static var sin_table: PackedInt32Array    # ANGLE_UNIT entries, one per angle unit
static var atan_table: PackedInt32Array   # ATAN_SIZE + 1 entries: atan(k / ATAN_SIZE) in angle units

# Loads the trig tables
static func _static_init() -> void:
	sin_table = _load_table(SIN_TABLE_PATH, GameBoard.ANGLE_UNIT)
	atan_table = _load_table(ATAN_TABLE_PATH, ATAN_SIZE + 1)

# Reads a table, one integer per line
static func _load_table(path: String, expected: int) -> PackedInt32Array:
	var table := PackedInt32Array()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_table_error("Cannot open %s (%s). If this is an exported game, add simulation/math/*.txt to the export preset's include_filter." % [path, error_string(FileAccess.get_open_error())])
	else:
		for line in file.get_as_text().split("\n", false):
			if line.strip_edges() != "":
				table.append(int(line))
		if table.size() != expected:
			_table_error("%s has %d values, %d expected." % [path, table.size(), expected])
	table.resize(expected)   # a broken table still has the right size: wrong values, no crash
	return table

# Reports a missing or broken table
static func _table_error(message: String) -> void:
	push_error("Math: " + message)
	if DisplayServer.get_name() != "headless":
		OS.alert(message, "Math tables missing")

# Sine of an angle, scaled by 65536
static func isin(angle: int) -> int:
	return sin_table[angle & GameBoard.ANGLE_MASK]

# Cosine of an angle, scaled by 65536 (isin a quarter turn later)
static func icos(angle: int) -> int:
	return sin_table[(angle + GameBoard.QUARTER_TURN) & GameBoard.ANGLE_MASK]

# Angle of a vector (dx, dy), using the atan table (0, 0 gives DOWN)
static func iatan2(dx: int, dy: int) -> int:
	if dx == 0 and dy == 0:
		return GameBoard.QUARTER_TURN
	var ax := absi(dx)
	var ay := absi(dy)
	var a: int
	if ax >= ay:
		a = atan_table[ay * ATAN_SIZE / ax]
	else:
		a = GameBoard.QUARTER_TURN - atan_table[ax * ATAN_SIZE / ay]
	if dx < 0:
		a = GameBoard.ANGLE_UNIT / 2 - a
	if dy < 0:
		a = GameBoard.ANGLE_UNIT - a
	return a & GameBoard.ANGLE_MASK

# Angle and speed to a velocity per frame
static func velocity(angle: int, speed: int) -> Vector2i:
	return Vector2i(
		(icos(angle) * speed) / GameBoard.TRIG_SCALE,
		(isin(angle) * speed) / GameBoard.TRIG_SCALE
	)

# Progress of a movement (0 to 65536) after `elapsed` of `total` frames, for
# an easing mode (ECLParser.Easing). A movement of 0 frames is already done.
static func easing(elapsed: int, total: int, mode: int) -> int:
	var s := GameBoard.TRIG_SCALE
	if total <= 0:
		return s
	var p: int = elapsed * s / total
	var q: int = s - p
	match mode:
		ECLParser.Easing.LINEAR:
			return p
		ECLParser.Easing.IN:
			return p * p / s
		ECLParser.Easing.OUT:
			return s - q * q / s
		ECLParser.Easing.IN_OUT:
			if p < s / 2:
				return 2 * p * p / s
			return s - 2 * q * q / s
		ECLParser.Easing.IN_CUBIC:
			return p * p / s * p / s
		ECLParser.Easing.OUT_CUBIC:
			return s - q * q / s * q / s
		ECLParser.Easing.IN_OUT_CUBIC:
			if p < s / 2:
				return 4 * (p * p / s) * p / s
			return s - 4 * (q * q / s) * q / s
		ECLParser.Easing.IN_SINE:
			return s - icos(p * GameBoard.QUARTER_TURN / s)
		ECLParser.Easing.OUT_SINE:
			return isin(p * GameBoard.QUARTER_TURN / s)
		ECLParser.Easing.IN_OUT_SINE:
			return (s - icos(p * (GameBoard.ANGLE_UNIT / 2) / s)) / 2
		ECLParser.Easing.IN_BACK:
			var p2 := p * p / s
			var p3 := p2 * p / s
			return (BACK_C3 * p3 - BACK_C1 * p2) / s
		ECLParser.Easing.OUT_BACK:
			var r := p - s
			var r2 := r * r / s
			var r3 := r2 * r / s
			return s + (BACK_C3 * r3 + BACK_C1 * r2) / s
		ECLParser.Easing.SMOOTH:
			var p2 := p * p / s
			var p3 := p2 * p / s
			return 3 * p2 - 2 * p3
	push_error("Math.easing: unknown easing mode %d" % mode)
	return p

# Division rounded down, below 0 too
static func floor_div(a: int, b: int) -> int:
	@warning_ignore("integer_division")
	return a / b if a % b == 0 or (a < 0) == (b < 0) else a / b - 1

# Square root, rounded down
static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	# Start from a power of two at least sqrt(n) (not n itself: far fewer
	# steps for big n). Same result: Newton's method from any start at or
	# above the root ends on floor(sqrt(n)).
	var x := 1
	var m := n
	while m > 0:
		m >>= 2
		x <<= 1
	var y := (x + n / x) / 2
	while y < x:
		x = y
		y = (x + n / x) / 2
	return x
