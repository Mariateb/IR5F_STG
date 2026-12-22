extends RefCounted
class_name Items

# ---------------------------------------------------------------------------
# Item pool: items pop up, fall, and are all collected above the collection line
# ---------------------------------------------------------------------------

const MAX_ITEMS := 1024

enum Kind { POWER, POINT, BIG_POWER, BOMB, LIFE, FULL_POWER, LIFE_PIECE }

# Region of each kind in items.png (pixels), drawn centered on the item
const SHEET_REGIONS := [
	Rect2(0, 16, 16, 16),   # POWER        small P
	Rect2(16, 0, 16, 16),   # POINT        blue
	Rect2(0, 0, 16, 16),    # BIG_POWER    big P
	Rect2(32, 0, 16, 16),   # BOMB         B
	Rect2(48, 0, 16, 16),   # LIFE         1up
	Rect2(64, 0, 16, 16),   # FULL_POWER   F
	Rect2(48, 16, 16, 16),  # LIFE_PIECE   small heart: PlayerState.LIFE_PIECES make a life
]

# Dropped items pop up a little (about 33 px, half a second) then fall.
# (Was -3 px and 8: they rose 144 px, off the top of the screen.)
const POP_SPEED := -5 * GameBoard.UNIT / 2  # upward speed when dropped
const GRAVITY := 24                         # added to the falling speed every frame (units)
const FALL_SPEED := 2 * GameBoard.UNIT      # top falling speed
const FLY_SPEED := 8 * GameBoard.UNIT       # flying to the player
const PICKUP_RADIUS := 20 * GameBoard.UNIT  # touching distance (item to player center)
const ATTRACT_RADIUS := 48 * GameBoard.UNIT          # closer than this, an item flies to the player
const ATTRACT_RADIUS_FOCUS := 80 * GameBoard.UNIT    # the same while focused (wider, like the originals)
const COLLECT_LINE := 128 * GameBoard.UNIT  # above this line, every item flies to the player
const SCATTER := 32                         # how far apart (px) a drop spreads its items

var is_used: PackedByteArray
var kind: PackedByteArray
var x_pos: PackedInt32Array
var y_pos: PackedInt32Array
var x_speed: PackedInt32Array
var y_speed: PackedInt32Array
var flying: PackedByteArray        # 1: flying to the player (collected)
var full_value: PackedByteArray    # 1: collected from above the line (points: full value)
var cursor := 0                    # where the search for a free slot starts

# Makes the item pool
func _init() -> void:
	for array_name in ["is_used", "kind", "x_pos", "y_pos", "x_speed", "y_speed", "flying", "full_value"]:
		var array = get(array_name)
		array.resize(MAX_ITEMS)
		set(array_name, array)

# Spawns one item
func spawn(p_kind: int, x: int, y: int, p_x_speed: int = 0) -> int:
	for n in MAX_ITEMS:
		var slot := (cursor + n) % MAX_ITEMS
		if is_used[slot]:
			continue
		cursor = (slot + 1) % MAX_ITEMS
		is_used[slot] = 1
		kind[slot] = p_kind
		x_pos[slot] = clampi(x, 0, GameBoard.FIELD_WIDTH)
		y_pos[slot] = y
		x_speed[slot] = p_x_speed
		y_speed[slot] = POP_SPEED
		flying[slot] = 0
		full_value[slot] = 0
		return slot
	return -1

# `count` items of a kind around (x, y), spread over a deterministic pattern
@warning_ignore("integer_division")
# Spawns several items around a point
func drop(p_kind: int, count: int, x: int, y: int) -> void:
	for k in mini(count, MAX_ITEMS):
		# A spiral of points: the first item in the middle, the others around it
		var a := k * 1500                        # angle units: about 132 degrees apart
		var r := (0 if k == 0 else 8 + 4 * k) if count > 1 else 0
		r = mini(r, SCATTER)
		var ox := Math.icos(a) * r * GameBoard.UNIT / GameBoard.TRIG_SCALE
		var oy := Math.isin(a) * r * GameBoard.UNIT / GameBoard.TRIG_SCALE
		spawn(p_kind, x + ox, y + oy)

# Moves every item. collecting: every item flies to the player (above the
# line, or after a bomb). Calls take(kind, full) for each item picked up.
@warning_ignore("integer_division")
# Moves every item and picks up those touching the player
func step(player: PlayerState, collecting: bool, take: Callable) -> void:
	var can_pick := player.state == PlayerState.State.ALIVE
	var attract: int = ATTRACT_RADIUS_FOCUS if player.is_focus else ATTRACT_RADIUS
	var i := -1
	while true:
		i = is_used.find(1, i + 1)   # next item (find skips the free slots natively)
		if i == -1:
			break
		if can_pick and collecting and flying[i] == 0:
			flying[i] = 1
			full_value[i] = 1
		elif can_pick and flying[i] == 0:
			# Close enough: drawn in (value by height, as when touched)
			var ax := player.x_pos - x_pos[i]
			var ay := player.y_pos - y_pos[i]
			if ax * ax + ay * ay <= attract * attract:
				flying[i] = 1
		if flying[i] and can_pick:
			var ddx := player.x_pos - x_pos[i]
			var ddy := player.y_pos - y_pos[i]
			var dist := Math.isqrt(ddx * ddx + ddy * ddy)
			if dist <= FLY_SPEED:
				x_pos[i] = player.x_pos
				y_pos[i] = player.y_pos
			else:
				x_pos[i] += ddx * FLY_SPEED / dist
				y_pos[i] += ddy * FLY_SPEED / dist
		else:
			flying[i] = 0   # the player died while it was flying: it falls again
			y_speed[i] = mini(y_speed[i] + GRAVITY, FALL_SPEED)
			x_pos[i] += x_speed[i]
			y_pos[i] += y_speed[i]
		if can_pick:
			var px := player.x_pos - x_pos[i]
			var py := player.y_pos - y_pos[i]
			if px * px + py * py <= PICKUP_RADIUS * PICKUP_RADIUS:
				is_used[i] = 0
				take.call(kind[i], full_value[i] == 1, y_pos[i])
				continue
		if y_pos[i] > GameBoard.FIELD_HEIGHT + 16 * GameBoard.UNIT:
			is_used[i] = 0

# Clears every item
func clear() -> void:
	is_used.fill(0)
