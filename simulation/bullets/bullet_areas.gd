extends RefCounted
class_name BulletAreas

# ---------------------------------------------------------------------------
# Areas of the field that last for a while (a part of GameState):
#   ATTRACT   pulls bullets toward its middle, or pushes them away (XAT)
#   ZONE      a circle or a box that slows bullets down, changes their color
#             or bursts them (XZN)
#   WARNING, WARNING_LINE   only drawn: something dangerous is coming (WAR, WLN)
# What they do to the bullets: BulletSimulation.apply_areas_gd (and BulletCore).
# How they look: AreaRenderer.
# An area is gone with its time, or with the enemy that made it.
# ---------------------------------------------------------------------------

enum Kind { ATTRACT, ZONE, WARNING, WARNING_LINE }

const MAX_AREAS := 64
const ON_ENEMY := -1073741824   # as an X: stays on the enemy as it moves

# What apply_areas needs, in its order (also in bullet_core.cpp)
enum Param { KIND, X, Y, RADIUS, WIDTH, HEIGHT, GROUP, STRENGTH, SPEED, COLOR, BURST, COUNT }

var is_used := PackedByteArray()
var params := PackedInt32Array()      # Param.COUNT per area (a line: its length is in HEIGHT)
var angle := PackedInt32Array()       # of a line
var age := PackedInt32Array()
var time := PackedInt32Array()        # 0 = as long as its enemy is there
var visible := PackedByteArray()
var owner := PackedInt32Array()
var owner_gen := PackedInt32Array()
var follows := PackedByteArray()      # stays on its enemy

# Makes the pool
func _init() -> void:
	is_used.resize(MAX_AREAS)
	params.resize(MAX_AREAS * Param.COUNT)
	angle.resize(MAX_AREAS)
	age.resize(MAX_AREAS)
	time.resize(MAX_AREAS)
	visible.resize(MAX_AREAS)
	owner.resize(MAX_AREAS)
	owner_gen.resize(MAX_AREAS)
	follows.resize(MAX_AREAS)

# Adds an area. Returns its slot, -1 if there are too many
func add(values: PackedInt32Array, p_angle: int, p_time: int, p_visible: bool, p_owner: int, p_owner_gen: int, p_follows: bool) -> int:
	var slot := is_used.find(0)
	if slot == -1:
		ScriptReport.error("%d areas at most" % MAX_AREAS, "%d zones, attractions and warnings at most: this one is ignored" % MAX_AREAS)
		return -1
	is_used[slot] = 1
	for k in Param.COUNT:
		params[slot * Param.COUNT + k] = values[k]
	angle[slot] = p_angle
	age[slot] = 0
	time[slot] = maxi(p_time, 0)
	visible[slot] = int(p_visible)
	owner[slot] = p_owner
	owner_gen[slot] = p_owner_gen
	follows[slot] = int(p_follows)
	return slot

# The camera moved: they stay where they are in the level. (The ones on an
# enemy go back to it in step)
func carry(by: Vector2i) -> void:
	for a in MAX_AREAS:
		params[a * Param.COUNT + Param.X] -= by.x
		params[a * Param.COUNT + Param.Y] -= by.y

# Removes them all
func clear() -> void:
	is_used.fill(0)

# Simulates one frame, before the bullets move
func step(bullets: BulletManager, enemies: EnemyManager) -> void:
	var rows := PackedInt32Array()
	var a := is_used.find(1)
	while a != -1:
		var o := owner[a]
		if (time[a] > 0 and age[a] >= time[a]) or enemies.is_used[o] == 0 or enemies.generation[o] != owner_gen[a]:
			is_used[a] = 0
		else:
			age[a] += 1
			var row := a * Param.COUNT
			if follows[a]:
				params[row + Param.X] = enemies.x_pos[o]
				params[row + Param.Y] = enemies.y_pos[o]
			if params[row + Param.KIND] <= Kind.ZONE:
				rows.append_array(params.slice(row, row + Param.COUNT))
		a = is_used.find(1, a + 1)
	if not rows.is_empty():
		bullets.apply_areas(rows)
