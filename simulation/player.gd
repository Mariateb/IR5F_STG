extends RefCounted
class_name PlayerState

# ---------------------------------------------------------------------------
# The player: where it is, and everything the HUD shows (lives, bombs, power,
# score, graze). This file is the data and the movement; what happens to the
# player (shooting, getting hit, bombs, items, bonuses) is PlayerRules, run by
# GameState.step() after the enemies and bullets have moved.
#
# Units: positions in units (256 = 1 px), power in hundredths (100 = 1.00).
# All game state: saved by GameState.snapshot(), part of the state hash
# (except `character`, the stats it was made from: an object, not state).
#
# The character's own stats (speeds, hitbox, starting lives and bombs, bomb,
# shots, options) come from its JSON file: Character, res://character/.
# The constants below are the rules every character shares.
# ---------------------------------------------------------------------------

# Inputs are stored as a single int with one bit per button
const IN_UP := 1
const IN_DOWN := 2
const IN_LEFT := 4
const IN_RIGHT := 8
const IN_SHOT := 16
const IN_FOCUS := 32
const IN_CHARGE := 64
const IN_BOMB := 128
const IN_CONTINUE := 256   # chosen on the game over screen: it isn't a button, but a replay records it like one

# --- Rules shared by every character (tune here) ------------------------------
const MAX_LIVES := 8
const LIFE_PIECES := 2             # life pieces that make a life (the HUD shows a half heart)
const MAX_BOMBS := 8
const MAX_POWER := 400              # 4.00
const POWER_PER_OPTION := 100       # one option per 1.00 of power
const MAX_OPTIONS := 4              # a character's option spots must cover 1 to MAX_OPTIONS
const RESPAWN_INVINCIBLE := 180     # frames of invincibility after respawning
const RESPAWN_DELAY := 42           # frames between dying and coming back (0.7 s)
const SPAWN_X := 192 * GameBoard.UNIT       # where the player starts and respawns
const SPAWN_Y := 400 * GameBoard.UNIT
const EXTENDS := [10000000, 25000000, 50000000, 100000000]   # score for each extra life

const MAX_CONTINUES := 3            # after a game over, in one game

# HIT = can still bomb, DEAD = can't bomb and is gone
enum State { ALIVE, HIT, GAME_OVER, DEAD }

# The character being played (name, stats, art): not game state
var character: Character

# --- Position and movement ---------------------------------------------------
var x_pos: int = SPAWN_X
var y_pos: int = SPAWN_Y

var normal_speed: int         # from the character
var focused_speed: int
var is_focus: bool = false
var hitbox_radius: int

# Where each option is now, as an offset from the player (units). New options
# start on the player and glide out (Character.option_ease)
var option_x := PackedInt32Array([0, 0, 0, 0])
var option_y := PackedInt32Array([0, 0, 0, 0])

# --- Input of this frame and the last one (to see presses) -------------------
var input := 0
var last_input := 0

# --- Life ----------------------------------------------------------------------
var state: int = State.ALIVE
var state_timer := 0        # HIT: frames left to bomb
var invincible := 0         # frames left
var bomb_timer := 0         # frames left of the current bomb (0 = not bombing)
var lives := 0             # spare lives (set from the character)
var life_pieces := 0       # toward the next life (LIFE_PIECES)
var bombs := 0
var power := 0
var deaths := 0
var continues := 0          # used so far, MAX_CONTINUES at most
var bombs_used := 0
var infinite_lives := false   # practice: dying never costs a life (still counted in deaths)
var never_hit := false        # (FOR TESTING) invincible: nothing hits, so no death clears (profiling)

# --- Score -----------------------------------------------------------------------
var score := 0
var graze := 0
var next_extend := 0        # index in EXTENDS of the next extra life

# --- Spell card bonus --------------------------------------------------------------
# One entry per card (EnemyState.MAX_CARDS)
var spell_seen := card_flags()        # a spell card is running (seen by PlayerRules)
var bonus_lost_seen := card_flags()   # the script took the card's bonus away, or its goal isn't reached
var spell_failed := card_flags()      # the player died or bombed during it: no bonus
var spell_serial_seen := card_values()   # EnemyState.spell_serial of the card being followed
var spell_frames_seen := card_values()   # its timer length
var spell_type_seen := card_values()     # its type (ECLNames.CardTypes)
var spell_timer_seen := card_values()    # its time left, last frame it ran
var team_clears_seen := 0   # EnemyState.team_clears, for the bullets it clears
var is_team_captured := false   # a card was captured since the team's attacks began
var last_bonus := 0         # the last bonus won (for the HUD), 0 = none
var bonus_timer := 0        # frames left to show it ("Spell Card Bonus!")
var dissolve_timer := 0     # frames left to show "Dissolve Spell" (hit during a Last Word)
var collect_timer := 0      # frames left of collecting every item (after a capture)

# --- What scripts do to the player (P instructions) -------------------------------
# The rules a script can change (PRL), in the order of ECLNames.Rules. A new
# stage, or a restart, starts with these again
const RULES: Array[int] = [1, 1, 1, 500, Items.COLLECT_LINE, 100]   # can bomb, can shoot, can focus, points of a graze, collection line, power lost when dying
var rule := PackedInt32Array(RULES)
var is_struck := false      # a script hits the player this frame (PHI)

enum Effect { PUSH, PULL, SPEED, AREA, CONTROL }   # CONTROL: the keys don't move the player, a script does (PCT)
const WHOLE_FIELD: Array[int] = [0, 0, GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT]
var effect_on := PackedByteArray([0, 0, 0, 0, 0])            # index: Effect
var effect_time := PackedInt32Array([0, 0, 0, 0, 0])         # frames left, 0 = as long as its enemy is there
var effect_owner := PackedInt32Array([0, 0, 0, 0, 0])        # the enemy that started it
var effect_owner_gen := PackedInt32Array([0, 0, 0, 0, 0])
var is_led := false                                       # a script moves it along a path: the keys wait (EnemyMovement.move_player)
var push_angle := 0
var push_speed := 0                                       # units per frame
var pull_x := 0
var pull_y := 0
var pull_speed := 0
var speed_share := 256                                    # 256 = the character's own speed
var area := PackedInt32Array(WHOLE_FIELD)                 # left, top, right, bottom: where it can go
var area_target := PackedInt32Array(WHOLE_FIELD)          # what the area is changing to
var area_frames := 0                                      # in that many frames

# A player playing p_character (default: Character.DEFAULT_ID's file)
func _init(p_character: Character = null) -> void:
	character = p_character if p_character != null else Character.load_id(Character.DEFAULT_ID)
	normal_speed = character.normal_speed
	focused_speed = character.focused_speed
	hitbox_radius = character.hitbox_radius
	lives = character.start_lives
	bombs = character.start_bombs

# Simulates one frame of the player
func step(p_input: int) -> void:
	read_input(p_input)
	step_area()
	if state == State.GAME_OVER or state == State.DEAD:
		count_effects()
		return
	is_focus = (input & IN_FOCUS) != 0 and rule[ECLNames.Rules.CAN_FOCUS] != 0
	var speed := speed_now()
	var dx := input_x()
	var dy := input_y()
	if effect_on[Effect.CONTROL] == 1 or is_led:
		speed = 0

	if dx != 0 and dy != 0:
		@warning_ignore("integer_division")
		speed = speed * GameBoard.DIAGONAL_MUL / 256

	x_pos += dx * speed
	y_pos += dy * speed
	push_and_pull()
	stay_in_area()
	count_effects()
	move_options()

# ---------------------------------------------------------------------------
# What scripts do to the player. One effect of each kind at a time: a new one
# replaces it. They stop by themselves with their time, or with the enemy that
# started them (EnemyManager.stop_player_effects)
# ---------------------------------------------------------------------------

# Notes that an effect starts (its numbers: set by the caller)
func start_effect(effect: int, time: int, p_owner: int, p_owner_gen: int) -> void:
	effect_on[effect] = 1
	effect_time[effect] = maxi(time, 0)
	effect_owner[effect] = p_owner
	effect_owner_gen[effect] = p_owner_gen

# Stops an effect
func stop_effect(effect: int) -> void:
	effect_on[effect] = 0
	match effect:
		Effect.SPEED:
			speed_share = 256
		Effect.AREA:
			area = PackedInt32Array(WHOLE_FIELD)
			area_target = PackedInt32Array(WHOLE_FIELD)
			area_frames = 0

# Counts down the effects that have a time
func count_effects() -> void:
	for effect in Effect.size():
		if effect_on[effect] == 1 and effect_time[effect] > 0:
			effect_time[effect] -= 1
			if effect_time[effect] == 0:
				stop_effect(effect)

# Where the player can go, from one corner to the other, after `over` frames
func set_area(x1: int, y1: int, x2: int, y2: int, over: int) -> void:
	area_target = PackedInt32Array([
		clampi(mini(x1, x2), 0, GameBoard.FIELD_WIDTH), clampi(mini(y1, y2), 0, GameBoard.FIELD_HEIGHT),
		clampi(maxi(x1, x2), 0, GameBoard.FIELD_WIDTH), clampi(maxi(y1, y2), 0, GameBoard.FIELD_HEIGHT)])
	area_frames = maxi(over, 0)
	if area_frames == 0:
		area = area_target.duplicate()

# Changes the area a little
@warning_ignore("integer_division")
func step_area() -> void:
	if area_frames == 0:
		return
	for k in 4:
		area[k] += (area_target[k] - area[k]) / area_frames
	area_frames -= 1

# Back inside the area (its edges push the player along)
func stay_in_area() -> void:
	x_pos = clampi(x_pos, area[0], area[2])
	y_pos = clampi(y_pos, area[1], area[3])

# Moves the player with the push and the pull
func push_and_pull() -> void:
	if effect_on[Effect.PUSH] == 1:
		var by := Math.velocity(push_angle, push_speed)
		x_pos += by.x
		y_pos += by.y
	if effect_on[Effect.PULL] == 1:
		var to_x := pull_x - x_pos
		var to_y := pull_y - y_pos
		if pull_speed > 0 and to_x * to_x + to_y * to_y <= pull_speed * pull_speed:
			x_pos = pull_x   # there: it doesn't shake around it
			y_pos = pull_y
		else:
			var by := Math.velocity(Math.iatan2(to_x, to_y), pull_speed)
			x_pos += by.x
			y_pos += by.y

# Units per frame, with the focus, the speed the scripts give and the bomb's
@warning_ignore("integer_division")
func speed_now() -> int:
	var speed := (focused_speed if is_focus else normal_speed) * speed_share / 256
	return speed * character.bomb_speed / 256 if bomb_timer > 0 else speed

# The direction the keys ask for: -1, 0 or 1
func input_x() -> int:
	return int(held(IN_RIGHT)) - int(held(IN_LEFT))

func input_y() -> int:
	return int(held(IN_DOWN)) - int(held(IN_UP))

# Another stage, or the same one again: nothing of the scripts is left
func forget_stage() -> void:
	for effect in Effect.size():
		stop_effect(effect)
	rule = PackedInt32Array(RULES)
	is_struck = false
	is_led = false
	bomb_timer = 0
	collect_timer = 0
	dissolve_timer = 0
	spell_seen.fill(0)
	spell_serial_seen.fill(0)
	team_clears_seen = 0
	is_team_captured = false

# A flag, or a number, for each card
static func card_flags() -> PackedByteArray:
	var flags := PackedByteArray()
	flags.resize(EnemyState.MAX_CARDS)
	return flags
static func card_values() -> PackedInt32Array:
	var values := PackedInt32Array()
	values.resize(EnemyState.MAX_CARDS)
	return values

# Notes the buttons of this frame
func read_input(p_input: int) -> void:
	last_input = input
	input = p_input

# Each option slides part of the way to its spot (eases out); unused ones
# wait on the player
@warning_ignore("integer_division")
# Moves the options
func move_options() -> void:
	var count := option_count()
	for k in MAX_OPTIONS:
		var target := Vector2i.ZERO
		if k < count:
			target = character.option_offsets[count - 1][1 if is_focus else 0][k]
		option_x[k] = glide(option_x[k], target.x)
		option_y[k] = glide(option_y[k], target.y)

@warning_ignore("integer_division")
# Moves a value part of the way to its target
func glide(now: int, target: int) -> int:
	var step := (target - now) / character.option_ease
	if step == 0:
		return target   # the last few units: snap
	return now + step

# --- Questions -------------------------------------------------------------------

# True only on the frame a button is pressed
func pressed(bit: int) -> bool:
	return (input & bit) != 0 and (last_input & bit) == 0

# True while a button is held
func held(bit: int) -> bool:
	return (input & bit) != 0

# False once it's game over
func is_playing() -> bool:
	return state != State.GAME_OVER

# Test for a game over the player can come back from
func can_continue() -> bool:
	return state == State.GAME_OVER and continues < MAX_CONTINUES

# Test for invincibility
func is_vulnerable() -> bool:
	return state == State.ALIVE and invincible == 0 and bomb_timer == 0 and not never_hit

@warning_ignore("integer_division")
# Number of options from the power (one per 1.00)
func option_count() -> int:
	return mini(power / POWER_PER_OPTION, MAX_OPTIONS)

# Get absolute position of an option
func option_position(k: int) -> Vector2i:
	return Vector2i(x_pos + option_x[k], y_pos + option_y[k])
