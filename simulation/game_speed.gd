extends RefCounted
class_name GameSpeed

# ---------------------------------------------------------------------------
# Slow motion (SLO, set_game_speed). The game isn't simulated in smaller steps:
# some frames are skipped, so everything stays exact. At half speed, the world
# moves every other frame.
#
# GameState.step() asks next_frame() if the world moves this time. In between,
# nothing does, or only the player and their shots (spares_player).
#
# Drawn between two of its frames by SmoothMotion. A part of GameState, out of
# the state hash while the speed is normal.
# ---------------------------------------------------------------------------

const NORMAL := 256    # 1x
const SLOWEST := 26    # 0.1x

var speed := NORMAL
var target := NORMAL       # what the speed is changing to
var change_left := 0       # in that many frames (real ones)
var spares_player := false # the player and their shots keep their speed
var share := 0             # how far the world is between two of its frames, in 256ths
var owner := -1            # the enemy that asked: normal again once it's gone
var owner_gen := 0
var keys := 0              # the player's keys on the last frame, skipped or not
var pressed := 0           # those pressed since the world last moved
var is_between := false    # the last frame was a skipped one (for the drawing: not game state)

# Test for a game that isn't slowed down
func is_normal() -> bool:
	return speed == NORMAL and change_left == 0

# Changes the speed, little by little over some frames
func change(to: int, frames: int, p_spares_player: bool, p_owner: int, p_owner_gen: int, p_keys: int) -> void:
	if is_normal():
		keys = p_keys
	target = clampi(to, SLOWEST, NORMAL)
	change_left = maxi(frames, 0)
	spares_player = p_spares_player
	owner = p_owner
	owner_gen = p_owner_gen
	if change_left == 0:
		speed = target
		if is_normal():
			reset()

# Normal speed again, with nothing left of the slow motion
func reset() -> void:
	speed = NORMAL
	target = NORMAL
	change_left = 0
	spares_player = false
	share = 0
	owner = -1
	owner_gen = 0
	keys = 0
	pressed = 0
	is_between = false

# Each frame of a slowed game: true if the world moves
@warning_ignore("integer_division")
func next_frame(input: int) -> bool:
	pressed |= input & ~keys
	keys = input
	if change_left > 0:
		speed += (target - speed) / change_left
		change_left -= 1
		if is_normal():
			var waiting := pressed
			reset()
			pressed = waiting
			return true
	share += speed
	is_between = share < NORMAL
	if not is_between:
		share -= NORMAL
	return not is_between

# The world stands still for something else (a dialogue): no key is waiting
func wait_for_dialogue(input: int) -> void:
	keys = input
	pressed = 0
	is_between = false
