extends RefCounted
class_name EnemyAnimation

# Which picture of its sheet each enemy shows (the looks with a "frame" in
# assets.json: AssetList). Three animations:
#   idle     over and over, while it stays there
#   move     once, then its last picture as long as it moves; drawn for going
#            right, turned around for going left
#   attack   once, when a boss starts a spell card
# Drawing only: it looks at where the enemies are, never changes them.

const MOVE_SPEED := 0.5     # px a frame across the field: slower than this, it's idle
const STILL_FRAMES := 5     # frames it has to be slow for before it stops moving

enum Playing { IDLE, MOVE, ATTACK }

var enemies: EnemyManager
# Per enemy
var generation := PackedInt32Array()
var last_x := PackedInt32Array()
var playing := PackedByteArray()
var time := PackedInt32Array()        # frames since the animation started
var still := PackedInt32Array()       # frames since it last moved
var goes_left := PackedByteArray()
var last_serial := PackedInt32Array()   # per card

func _init(p_enemies: EnemyManager) -> void:
	enemies = p_enemies
	for list in [generation, last_x, playing, time, still, goes_left]:
		list.resize(GameBoard.MAX_ENEMIES)
	generation.fill(-1)
	last_serial = enemies.spell_serial.duplicate()

# After `frames` frames of the game, for the enemies that are there
func update(slots: PackedInt32Array, frames: int) -> void:
	var starts := PackedInt32Array()   # the bosses that start a card
	for card in EnemyState.MAX_CARDS:
		if enemies.spell_serial[card] != last_serial[card] and enemies.spell_active[card]:
			starts.append(enemies.boss_with(card))
		last_serial[card] = enemies.spell_serial[card]
	if frames <= 0:
		return
	for i in slots:
		var look := AssetList.entry_of("looks", enemies.sprite[i])
		if look.get("frame", []).is_empty():
			continue
		if generation[i] != enemies.generation[i]:
			generation[i] = enemies.generation[i]
			last_x[i] = enemies.x_pos[i]
			play(i, Playing.IDLE)
			still[i] = STILL_FRAMES
			goes_left[i] = 0
		time[i] += frames
		var speed := (enemies.x_pos[i] - last_x[i]) / float(GameBoard.UNIT) / frames
		last_x[i] = enemies.x_pos[i]
		still[i] = 0 if absf(speed) >= MOVE_SPEED else still[i] + frames
		if i in starts and not look.attack.is_empty():
			play(i, Playing.ATTACK)
		elif playing[i] == Playing.ATTACK and time[i] < look.attack[1] * look.frame_time:
			continue   # till its end
		elif still[i] == 0 and not look.move.is_empty():
			if playing[i] != Playing.MOVE or goes_left[i] != int(speed < 0.0):
				play(i, Playing.MOVE)
			goes_left[i] = int(speed < 0.0)
		elif playing[i] != Playing.IDLE and still[i] >= STILL_FRAMES:
			play(i, Playing.IDLE)

func play(i: int, animation: Playing) -> void:
	playing[i] = animation
	time[i] = 0

# Test for an enemy drawn turned around
func is_flipped(i: int) -> bool:
	return playing[i] == Playing.MOVE and goes_left[i] == 1

# The part of its image an enemy shows, in px
@warning_ignore("integer_division")
func region(i: int) -> Rect2:
	var look := AssetList.entry_of("looks", enemies.sprite[i])
	if look.get("frame", []).is_empty() or generation[i] != enemies.generation[i]:
		return first_region(enemies.sprite[i])
	var pictures: Array = [look.idle, look.move, look.attack][playing[i]]
	var picture := time[i] / int(look.frame_time)
	picture = picture % int(pictures[1]) if playing[i] == Playing.IDLE else mini(picture, int(pictures[1]) - 1)
	return picture_region(look, int(pictures[0]) + picture)

# What a look shows when it isn't animated (cut-in, dialogue, draw_sprite): the
# first picture of its "idle", or its whole image
static func first_region(look_number: int) -> Rect2:
	var look := AssetList.entry_of("looks", look_number)
	if look.get("frame", []).is_empty():
		return Rect2(Vector2.ZERO, FieldRenderer.enemy_image(look_number).get_size())
	return picture_region(look, int(look.idle[0]))

# A picture of a sheet: they go from left to right, then down
@warning_ignore("integer_division")
static func picture_region(look: Dictionary, picture: int) -> Rect2:
	var size := Vector2(look.frame[0], look.frame[1])
	var columns := FieldRenderer.load_image(look.image).get_width() / int(size.x)
	return Rect2(Vector2(picture % columns, picture / columns) * size, size)
