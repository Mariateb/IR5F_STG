extends RefCounted
class_name EnemyState

# ---------------------------------------------------------------------------
# What an enemy is, and the state of its scripts.
#
# The enemies live in a pool of GameBoard.MAX_ENEMIES slots, like the bullets:
# enemy i is slot i of every "enemy state" array below. Each enemy runs up to
# MAX_THREADS script threads: thread state is indexed enemy * MAX_THREADS +
# thread number.
#
# EnemyManager is built in layers, each using the ones before it:
#   EnemyState     this file: the data, and small helpers on it (threads,
#                  bullet setup rows, random numbers)
#   EnemyMovement  how they move, and the player when a script moves it
#   EnemyControl   what happens to enemies: spawn, shoot, damage, death,
#                  stages, screen effects
#   EclVM          the script machine: variables, expressions, threads, and
#                  control flow (jumps, calls, loops, waiting)
#   EclActions     every other instruction (one case each, by family)
#   EnemyManager   setup and the frame: step(), bullet events
# The instructions themselves (signatures, documentation): ECLInstructions.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

# $0-$31 shared by an enemy's threads (fields), $32-$63 per thread (a method's
# variables). The built-ins start at 100
const VAR_COUNT := 64
const SHARED_VARS := 32
const LOCAL_VARS := VAR_COUNT - SHARED_VARS
const MAX_THREADS := 8
const EVENT_VARS := 5      # what a bullet event tells its thread (EnemyManager.run_events)
static var NO_CURVE := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])   # a thread without a curve
const CURVE_SIZE := 8   # BEZ: x0 y0 x1 y1 x2 y2 x3 y3. CRV: see Shape
enum Shape { SCRIPT, ADDRESS, START, END, P0, P1, P2, P3 }   # what CRV keeps
const CURVE_THREAD := GameBoard.MAX_ENEMIES * MAX_THREADS     # a spare thread, to compute the points of a CRV
const NO_PHASE := -0x7FFFFFFF    # next_phase_hp(): nothing stops the HP
const MAX_THRESHOLDS := 6     # ETH per HP bar, quiet ones included (a non-spell + 2 cards needs 2)
const CHILD_PARAMS := 4
const THREAD_PARAMS := 4
static var PLAYER_EVENTS := ECLNames.PlayerEvents.size()
const CALL_DEPTH := 8
const LOOP_DEPTH := 8
# Stops a thread stuck in a loop
const LOOP_WATCHED_FROM := 5000   # after this many, it looks for the loop that never waits, to say where it is
const MAX_INSTRUCTIONS_PER_TICK := 10000
const CHILD_RADIUS := 16 * GameBoard.UNIT

# Built-in variables ($X, $AIM...)
const VAR_X := 100
const VAR_Y := 101
const VAR_PX := 102
const VAR_PY := 103
const VAR_T := 104
const VAR_SLAVE := 105
const VAR_PARX := 106
const VAR_PARY := 107
const VAR_AIM := 108
const VAR_FW := 109
const VAR_FH := 110
const VAR_CX := 111
const VAR_CY := 112
const VAR_HP := 113
const VAR_LVL := 114
const VAR_DIST := 115
const VAR_RANG := 116
const VAR_TIME := 117
const VAR_ENEMIES := 118
const VAR_BOSS := 119
const VAR_PHP := 120
const VAR_SELFX := 121    # the enemy itself, even in a bullet event ($X is the bullet there)
const VAR_SELFY := 122
const VAR_BOSSX := 123
const VAR_BOSSY := 124
const VAR_BOSSHP := 125
const VAR_MOVING := 126   # 1 until a MOV / MRN / MBZ arrives
const VAR_NEW := 127      # the last enemy spawned (enemy_number)
const VAR_RESULT := 128   # what the last CAL returned (RET)
const VAR_RESULT2 := 129
const VAR_MAX_HP := 131   # its HP when it came (or at the last EHP)
const VAR_TASK := 130     # the last thread started (task_number)
const VAR_LASER := 138    # the last laser fired (laser_number)
const VAR_PLANE := 156    # the last plane added to the background (SceneryPlanes.plane_number)
const VAR_DECORATION := 157   # the last object, row or scatter added to it (SceneryObjects.object_number)
const VAR_WEATHER := 158   # the last mist, rain... started in it (SceneryWeather.effect_number)
# The player
const VAR_LIVES := 132
const VAR_BOMBS := 133
const VAR_POWER := 134    # in hundredths
const VAR_GRAZE := 135
const VAR_FOCUS := 136    # 1 while the focus button is held
const VAR_BOMBING := 137  # 1 during a bomb
const VAR_SAYING := 139   # 1 while a line of a dialogue waits to be passed
const VAR_TEAM := 152
const VAR_IN_TEAM := 153
const VAR_WAITING := 154
const VAR_SHARED := 155    # 1 while the team's shared attack is there (ETA)
const VAR_SCORE := 151
const VAR_ANSWER := 150
const VAR_GROUND := 149
const VAR_PSPEED := 148
const VAR_INY := 147
const VAR_INX := 146
const VAR_MAPH := 145
const VAR_MAPW := 144
const VAR_CAMY := 143
const VAR_CAMX := 142
const VAR_SKIPPING := 141
const VAR_STAGE := 140

const CFG := BulletManager.CFG_SIZE
const DEFAULT_BPM := 120

enum Move { VELOCITY, EASE, ORBIT, ORBIT_PARENT, CURVE, SHAPE, ITEM }   # ITEM: pops up and falls; CURVE: a Bezier (MBZ), SHAPE: a Curve class (MCR)

# ---------------------------------------------------------------------------
# Enemy state (one entry per enemy)
# ---------------------------------------------------------------------------

var is_used: PackedByteArray
var x_pos: PackedInt32Array
var y_pos: PackedInt32Array
var hp: PackedInt32Array
var is_boss: PackedByteArray
var age: PackedInt32Array
var radius: PackedInt32Array
var hp_max: PackedInt32Array       # HP at spawn / last EHP (for health bars)
var mortal: PackedByteArray        # 1 if it dies when its HP reaches 0 (spawned with HP > 0)
var dying: PackedByteArray         # 1 while its death code (EDT) runs
var death_label: PackedInt32Array  # EDT address, -1 = none
# HP thresholds (ETH), highest first
enum Threshold {
	ATTACK,   # the next attack starts there
	QUIET,    # no drops, its slaves stay, not a part of the bar (on_hp)
	PHASE,    # the same attack changes: the HP stops there, no drops, its slaves go (on_phase)
	HELD,     # a phase that isn't started yet (EPS): the HP stays there
}
var threshold_hp: PackedInt32Array     # when HP falls to this...
var threshold_label: PackedInt32Array  # ...this code runs alone (-1 = none)
var threshold_quiet: PackedByteArray   # a Threshold
# Code run when something happens to the player (EPL), PLAYER_EVENTS per enemy
var player_label: PackedInt32Array # its address, -1 = none
var player_task: PackedInt32Array  # the thread it ran on last (task_number): not started again while it's running
# Messages (MSG): what was said during the last frame, and the code that waits
# for one (EMS), MAX_MESSAGES per enemy. A message is a number (its name's hash)
const MAX_MESSAGES := 8
var messages := PackedInt32Array()       # heard during this frame
var next_messages := PackedInt32Array()  # sent since: heard during the next one
var message_wanted: PackedInt32Array     # which message starts the code
var message_label: PackedInt32Array      # its address, -1 = none
# What it is (ERO): an object doesn't hurt and isn't counted as an enemy, an
# item falls and is picked up
enum Role { ENEMY, OBJECT, ITEM }
var role: PackedByteArray
var touch_label: PackedInt32Array  # code run when the player touches it (ETC), -1 = none
var draw_label: PackedInt32Array   # code that draws it every frame (EDW), -1 = none
var is_touched: PackedByteArray    # 1 while the player does
var shot_label: PackedInt32Array   # code run when it's shot (ESH), -1 = none
var shot_damage: PackedInt32Array  # the damage of the last frame, told to that code
var wall_width: PackedInt32Array   # it's a wall of this size (EWA), 0 = not one
var wall_height: PackedInt32Array
var wall_count := 0                # how many are
var is_anchored: PackedByteArray   # 1: carried by the camera (EAN, TerrainState)
var class_number: PackedInt32Array # its class in the script, for enemy_class() (ECN), 0 = none
var kinds: PackedInt32Array        # the classes it is, among the ones the scripts look for: one bit each (EKI)
var bar_cards: PackedInt32Array        # spell cards declared (CRD) since the last EHP: the bar's colors
var health_bar: PackedByteArray        # where it is (ECLNames.HealthBars, EHB)
var bar_style: PackedByteArray         # how it shows the next attacks (ECLNames.BarStyles, EHB)
var sprite: PackedInt32Array       # ELK: look for the renderer, -1 = invisible
var portrait: PackedInt32Array         # number in AssetList.portraits, -1 = none (EPO)
var is_stage: PackedByteArray      # 1 for stage scripts (invisible, never despawn, not counted)
var entered: PackedByteArray       # 1 once it has been inside the field
var drop_power: PackedInt32Array   # EIT: power items dropped when shot down
var drop_points: PackedInt32Array  # EIT: point items dropped when shot down
var drop_pieces: PackedInt32Array  # EIT: life pieces dropped when shot down

# Family: generation changes every time a slot is reused
var parent: PackedInt32Array
var parent_gen: PackedInt32Array
var generation: PackedInt32Array

# Movement (EnemyMovement): every mode only computes dx/dy, applied in
# update_movement(). These arrays have one more slot, for the player when a
# script moves it (so do x_pos, y_pos, radius, parent and generation)
const PLAYER_SLOT := GameBoard.MAX_ENEMIES
const MOVERS := GameBoard.MAX_ENEMIES + 1
var move_mode: PackedByteArray
var dx: PackedInt32Array
var dy: PackedInt32Array
var angle: PackedInt32Array
var speed: PackedInt32Array
var turn: PackedInt32Array
var accel: PackedInt32Array
var turn_frames: PackedInt32Array   # how long they last, -1 = forever
var accel_frames: PackedInt32Array
var top_speed: PackedInt32Array     # where acceleration stops, 0 = nowhere
var home_turn: PackedInt32Array     # how much it can turn toward the player each frame
var home_frames: PackedInt32Array   # for how long, 0 = it doesn't, -1 = forever
var gravity_x: PackedInt32Array     # added to the fall every frame, in BulletManager.GRAVITY_SHIFT ths of a unit
var gravity_y: PackedInt32Array
var has_gravity: PackedByteArray    # 0 after stop_moving(), until the next order
var fall_x: PackedInt32Array
var fall_y: PackedInt32Array
var edge_mode: PackedByteArray      # at the edges of the field: a BulletState.WallMode
var edge_sides: PackedByteArray     # which ones (BulletState.WALL_*)
var edge_count: PackedInt32Array    # how many more times
var hits_walls: PackedByteArray     # 1: what's solid stops it (TerrainState.stop_entity)
var bounce_label: PackedInt32Array  # its on_bounce (MBE), -1 = none
var own_accel: PackedInt32Array     # its class's settings: move() starts from them (MST)
var own_accel_frames: PackedInt32Array
var own_turn: PackedInt32Array
var own_turn_frames: PackedInt32Array
var player_leader := -1             # the enemy whose script moves the player, -1 = nobody
var player_leader_gen := 0
var move_start_x: PackedInt32Array
var move_start_y: PackedInt32Array
var move_target_x: PackedInt32Array
var move_target_y: PackedInt32Array
var move_total_frames: PackedInt32Array
var move_elapsed_frames: PackedInt32Array
var move_easing: PackedInt32Array
var move_c1x: PackedInt32Array    # MBZ: the curve's two control points (the start and target are above). MCR: c1 is its first point
var move_c1y: PackedInt32Array
var move_c2x: PackedInt32Array
var move_c2y: PackedInt32Array
var move_shape: PackedInt32Array  # MCR: the curve, CURVE_SIZE per enemy (like t_curve after a CRV)
var orbit_cx: PackedInt32Array
var orbit_cy: PackedInt32Array
var orbit_radius: PackedInt32Array
var orbit_radius_speed: PackedInt32Array
var orbit_angle: PackedInt32Array
var orbit_speed: PackedInt32Array
var bound_x1: PackedInt32Array
var bound_y1: PackedInt32Array
var bound_x2: PackedInt32Array
var bound_y2: PackedInt32Array

# Script and shared variables ($0-$31)
var scripts: PackedInt32Array
var variables: PackedInt32Array

# ---------------------------------------------------------------------------
# Thread state (index = enemy * MAX_THREADS + thread number)
# ---------------------------------------------------------------------------

# Thread state: enemy * MAX_THREADS + thread
var t_active: PackedByteArray
var t_pointer: PackedInt32Array
var t_counter: PackedInt32Array
var t_call_depth: PackedByteArray  # CAL nesting depth per thread
var t_call_stack: PackedInt32Array  # return addresses, CALL_DEPTH per thread
var t_call_locals: PackedInt32Array  # caller's $32-$63, CALL_DEPTH * LOCAL_VARS per thread
var t_call_kept: PackedByteArray   # how many of them the call shares with its caller (CAK)
var t_call_loop: PackedByteArray  # caller's loop base, CALL_DEPTH per thread
var t_loop_depth: PackedByteArray  # open REP blocks per thread
var t_loop_base: PackedByteArray  # loop depth when the current subroutine was called
var t_loop_start: PackedInt32Array  # first instruction of each open loop, LOOP_DEPTH per thread
var t_loop_left: PackedInt32Array  # repetitions left (0 = forever), LOOP_DEPTH per thread
var t_from: PackedByteArray  # 1 while the thread fires from t_from_x, t_from_y (SFR)
var t_from_x: PackedInt32Array
var t_from_y: PackedInt32Array
var t_has_origin: PackedByteArray  # 1 for event threads: they act from a bullet's position
var t_origin_x: PackedInt32Array
var t_origin_y: PackedInt32Array
var t_src_bullet: PackedInt32Array # event threads: the bullet that started them (-1: none)
var t_src_gen: PackedInt32Array
var t_other: PackedInt32Array       # in a touch event (BTC): the other bullet, -1 = none
var t_other_gen: PackedInt32Array
var t_vars: PackedInt32Array      # $32-$63, LOCAL_VARS per thread
var t_result: PackedInt32Array    # what the last subroutine returned ($RES, $RES2)
var t_result2: PackedInt32Array
var t_serial: PackedInt32Array    # +1 each time the slot starts a thread (task_number)
var t_mirror: PackedByteArray     # > 0: each shot is also fired flipped left to right (MIR)
var t_curve: PackedInt32Array     # BEZ: 4 points (x, y) relative to where the thread fires from, CURVE_SIZE per thread
var t_is_shape: PackedByteArray   # 1 when t_curve is a CRV
var t_curve_next: PackedInt32Array   # SPC one by one: the next bullet's number (0 = not drawing)
var bullet_cfg: PackedInt32Array   # Bullet setup of each thread
var cur := 0                      # thread being executed
var player_events := 0            # what just happened to the player (bits, ECLNames.PlayerEvents), for EPL. Set by PlayerRules
var last_spawned := 0             # number of the last enemy a script spawned (0 = it couldn't), $NEW
var last_laser := 0               # number of the last laser a script fired, $LASER
var last_task := 0                # number of the last thread a script started, $TASK
var ordered := -1                 # who the running instruction acts on instead of its enemy (EOR), -1 = nobody
var expr_stack := PackedInt32Array()  # for expressions

var rng_state: int
var level := 0                    # difficulty, read by scripts as $LVL

# Spell cards (CRD / CEN), for the game to display and react to: one per boss of
# a fight. An enemy's is number card_slot: 0, but for the bosses of a team (ETJ),
# and it's its helpers' too
const MAX_CARDS := 3
var card_slot: PackedByteArray           # (one entry per enemy)
var spell_active: PackedByteArray
var spell_name: PackedStringArray
var spell_type: PackedInt32Array         # ECLNames.CardTypes (CTY)
var spell_frames: PackedInt32Array       # total duration, 0 = no timer (also set by TMR without a card)
var spell_timer: PackedInt32Array        # frames left, read by scripts as $TIME
var spell_delay: PackedInt32Array        # frames before the timer starts (TMR)
var spell_timed_out: PackedByteArray     # set when the timer reaches 0; the game decides what happens
var spell_goal: PackedStringArray        # what has to be done for the bonus (CGO), "" = only surviving
var goal_reached: PackedByteArray        # it's done (CGD)
var is_bonus_lost: PackedByteArray       # the script took the bonus away (CFL)
var is_card_cut: PackedByteArray         # another boss of the team ended it: no bonus
var spell_serial: PackedInt32Array       # +1 at each CRD: a card handed straight to the next still ends
# The bosses as shown over the field (ENA / ECR), as many
var boss_name: PackedStringArray
var boss_bars: PackedInt32Array          # stars: HP bars left after the current one

# A team of bosses who fight together (ETB). FIGHTING -> FALLING when its attack
# is shot down or out of time, DOWN once its attack stopped, READY for the next one
enum TeamState { NONE, FIGHTING, FALLING, DOWN, READY, OUT }
var in_team: PackedByteArray             # (one entry per enemy) it's a boss of the team
var is_waiting: PackedByteArray          # (one entry per enemy) for the others: it can't be shot
var team_state: PackedByteArray          # TeamState of the boss with each card
var team_size := 0                       # 0: there's no team
var team_rule := 0                       # ECLNames.TeamRules
var team_leader := 0                     # who runs it (enemy_number)
var is_team_started := false             # the leader is ready (ETS)
var team_round := 0                      # how many times they started attacks
var is_round_on := false                 # those attacks aren't all over
# An attack they all share (ETA): an enemy nobody sees runs it, midway between
# them. It has the card, the timer and the HP: theirs only follow
var is_sharing: PackedByteArray          # (one entry per enemy) a boss whose attack is that one
var team_host := 0                       # who runs it (enemy_number)
var team_clears := 0                     # +1 when they are: PlayerRules clears the bullets

# Stopped time (STP)
enum TimeStop { OFF, WORLD, PLAYER_TOO }
const TIME_STOP_SOUND := ECLNames.Sounds.TIME_STOP
var time_stop := TimeStop.OFF
var time_enemy := -1              # who stopped it: the only enemy that still acts
var time_thread := -1             # its thread: time goes on if it ends
# Code to run when the timer falls to a time (ETT), like a threshold: the
# soonest (the most time left) first
const MAX_ALARMS := 4             # per card
var alarm_enemy := PackedInt32Array()   # whose (enemy_number)
var alarm_card := PackedInt32Array()    # which card's timer
var alarm_time := PackedInt32Array()
var alarm_label := PackedInt32Array()

# Rows a script adds to the info panel, under Graze (PNL: Panel.show). They
# go away with the next stage
const MAX_PANEL_ROWS := 2
var panel_labels := PackedStringArray()
var panel_values := PackedInt32Array()
var panel_out_of := PackedInt32Array()   # 0: just the value, else value/out_of

# The title of the stage, over the field (STT, STS: show_title). It goes away with the next stage
const TITLE_FADE := 30                  # frames to come in, and as many to go
var title_lines := PackedStringArray(["", "", ""])   # the small line above, the title, the small line under it
var title_time := 0                     # how long it stays between the two fades, 0 = not shown
var title_age := 0                      # frames since it came

# Stage (start_stage): the enemy running the stage script
var section := ""                 # the last section() the stage went past
var skip_to := ""                 # skipping to this one (GameState.skip_to)
var stage_script := -1            # where its script starts (spawn_scripted's packed), -1 = no stage
var next_stage := -1              # at the end of the frame, this one starts (NXT, RST), -1 = none
var next_section := ""            # at this section
var kept := {}                    # values that go from a stage to the next (KEP): number of a name -> value
var stage_enemy := -1
var stage_gen := 0

# The music (MUS), for MusicPlayer. Like everything here it's saved: a rollback
# brings back the right one
var music := -1                   # number in AssetList.music, -1 = silence
var music_fade := 0               # frames the one before takes to fade out
var music_time := -1              # frames since it started (since the start of the game without one: 0 on its first frame)
var bpm := DEFAULT_BPM            # beats a minute (BPM), counted from first_beat on the music's clock
var first_beat := 0
var music_serial := 0             # +1 at each MUS (0: the script never chose one)

# Screen effects (SCR), for the renderer. Indexed by ECLNames.Screen:
#   DARK    radius of the visible circle around the player, in units (DARK_OFF or more: no darkness)
#   ROTATE  rotation of the field, in angle units
#   FLIP_X / FLIP_Y   0 = normal, 256 = mirrored (in between: the flip animation)
#   SHAKE   how far the field shakes, in units (dies down to 0 over the frames given)
const SCREEN_EFFECTS := 5
const DARK_OFF := 160 * 1024
const FLIP_FULL := 256
var screen_value: PackedInt32Array
var screen_target: PackedInt32Array
var screen_frames: PackedInt32Array

# The effects on the layers of the field (SLE), LAYER_DEFAULTS.size() per layer:
# ECLNames.Layers, then ECLNames.LayerFx
const LAYER_DEFAULTS: Array[int] = [0, 0, 0, 0, 256, 256, 256]
var layer_value := PackedInt32Array()
var layer_target := PackedInt32Array()
var layer_frames := PackedInt32Array()

# What the scripts drew this frame (on_draw; NOT in the game state): add_drawing
enum Drawing { LINE, CIRCLE, BOX, SPRITE, TEXT }
const MAX_DRAWINGS := 1000
var drawings := []

# Sounds of this frame (NOT in the game state)
var sounds := PackedInt32Array()
var sound_settings := PackedInt32Array()   # SOUND_SETTINGS per sound: volume, pitch, speed (256 = as it is)
const SOUND_SETTINGS := 3
const NORMAL_SOUND := 256

# What scripts printed this frame (PRT), [the print's number, its text] each (NOT in the game state)
var prints := []

# Enemies shot down this frame (HP reached 0), KILL_SIZE ints each: x, y,
# power items, point items, is boss, life pieces. Cleared at the start of every step();
# PlayerRules drops their items after the step. Output only (NOT_STATE).
const KILL_SIZE := 6
# Enemies killed this frame (NOT in the game state)
var kills := PackedInt32Array()
var bullet_manager: BulletManager
var lasers: LaserManager
var game_speed: GameSpeed          # slow motion (SLO), set by GameState
var dialogue := DialogueState.new()   # speech bubbles and portraits: its own part of GameState
var terrain := TerrainState.new()   # the camera, the map and the walls: its own part of GameState
var areas := BulletAreas.new()   # zones, attraction, warnings: its own part of GameState
# The lists of the scripts (ARA...): find_list -> its values
var lists := {}
var player: PlayerState
var scenery: SceneryState   # the stage background (G instructions); set by GameState

# ---------------------------------------------------------------------------
# Small helpers on the state
# ---------------------------------------------------------------------------

# An enemy as one number, for the scripts' variables: its slot and generation,
# so it can't be taken for another one that gets its slot later. 0 = nobody
func enemy_number(enemy: int) -> int:
	return 0 if enemy == -1 else generation[enemy] * GameBoard.MAX_ENEMIES + enemy

# The enemy with that number, -1 if it's gone
@warning_ignore("integer_division")
func find_enemy(number: int) -> int:
	if number <= 0:
		return -1
	var slot := number % GameBoard.MAX_ENEMIES
	return slot if is_used[slot] == 1 and generation[slot] == number / GameBoard.MAX_ENEMIES else -1

# Test for a MOV / MRN / MBZ on its way
func is_moving(enemy: int) -> bool:
	return move_mode[enemy] in [Move.EASE, Move.CURVE, Move.SHAPE]

# Test for a living parent
func has_parent(enemy: int) -> bool:
	var p := parent[enemy]
	return p != -1 and is_used[p] == 1 and generation[p] == parent_gen[enemy]

# Test for a running thread
func has_threads(enemy: int) -> bool:
	for t in MAX_THREADS:
		if t_active[enemy * MAX_THREADS + t]:
			return true
	return false

# Clears $0-$31
func clear_shared_vars(enemy: int) -> void:
	for v in SHARED_VARS:
		variables[enemy * SHARED_VARS + v] = 0

# Stops every thread
func stop_threads(enemy: int) -> void:
	if enemy == time_enemy:
		resume_time()
	for t in MAX_THREADS:
		t_active[enemy * MAX_THREADS + t] = 0

# A thread as one number, for the scripts' variables (like enemy_number)
func task_number(index: int) -> int:
	return 0 if index == -1 else t_serial[index] * MAX_THREADS + index % MAX_THREADS

# The thread of an enemy with that number, -1 if it's over
@warning_ignore("integer_division")
func find_task(enemy: int, number: int) -> int:
	var index := enemy * MAX_THREADS + number % MAX_THREADS
	return index if number > 0 and t_active[index] == 1 and t_serial[index] == number / MAX_THREADS else -1

const THREAD_LISTS := 64   # list numbers below this: each thread has its own; from there on: the enemy's
const MAX_LIST := 64       # values in a list
enum Holds { NUMBERS, ENEMIES, LASERS, TASKS }

# The key in `lists` of a list of the running thread, or of its enemy
func find_list(enemy: int, number: int) -> int:
	return cur * THREAD_LISTS + number if number < THREAD_LISTS else -1 - (enemy * THREAD_LISTS + number - THREAD_LISTS)

# Its values
func read_list(enemy: int, number: int) -> Array:
	return lists.get(find_list(enemy, number), [])

# Takes out of a list the enemies, lasers or tasks that are gone
func prune_list(enemy: int, number: int, holds: int) -> void:
	var list := read_list(enemy, number)
	for k in range(list.size() - 1, -1, -1):
		var there := true
		match holds:
			Holds.ENEMIES:
				var other := find_enemy(list[k])
				there = other != -1 and dying[other] == 0
			Holds.LASERS:
				there = lasers.find_laser(list[k]) != -1
			Holds.TASKS:
				there = find_task(enemy, list[k]) != -1
		if not there:
			list.remove_at(k)

# Starts a thread
func start_thread(enemy: int, address: int, source: int = -1) -> int:
	for t in MAX_THREADS:
		var index := enemy * MAX_THREADS + t
		if t_active[index] == 1:
			continue
		t_active[index] = 1
		t_pointer[index] = address
		t_counter[index] = 0
		t_call_depth[index] = 0
		t_loop_depth[index] = 0
		t_loop_base[index] = 0
		t_has_origin[index] = 0
		t_from[index] = 0
		t_src_bullet[index] = -1
		t_curve_next[index] = 0
		t_mirror[index] = 0 if source == -1 else t_mirror[source]
		t_serial[index] += 1
		for v in ECLScripts.script_locals[scripts[enemy]]:
			t_vars[index * LOCAL_VARS + v] = 0
		# The curve (BEZ): none, or the starting thread's, like the bullet setup
		if source != -1 or t_curve.slice(index * CURVE_SIZE, (index + 1) * CURVE_SIZE) != NO_CURVE:
			for k in CURVE_SIZE:
				t_curve[index * CURVE_SIZE + k] = 0 if source == -1 else t_curve[source * CURVE_SIZE + k]
		t_is_shape[index] = 0 if source == -1 else t_is_shape[source]
		# The bullet setup: the defaults, or the starting thread's (TGO).
		# Only the steps in use on either side (see used_cfg_end)
		var row := index * CFG
		if bullet_manager.use_core and BulletManager.CORE_VERSION >= BulletManager.CORE_TOUCHES:
			ClassDB.class_call_static(&"BulletCore", &"copy_setup", self, row, -1 if source == -1 else source * CFG, BulletManager.DEFAULT_CFG)
			return index
		var end := used_cfg_end(row)
		if source == -1:
			for k in end:
				bullet_cfg[row + k] = BulletManager.DEFAULT_CFG[k]
			for k in range(BulletManager.CFG_SPAWN, CFG):
				bullet_cfg[row + k] = BulletManager.DEFAULT_CFG[k]
		else:
			var src := source * CFG
			end = maxi(end, used_cfg_end(src))
			for k in end:
				bullet_cfg[row + k] = bullet_cfg[src + k]
			for k in range(BulletManager.CFG_SPAWN, CFG):
				bullet_cfg[row + k] = bullet_cfg[src + k]
		return index
	var message := "no free thread (%d at most for an enemy): this one doesn't start" % MAX_THREADS
	var in_stg := "this enemy already runs %d methods: one more doesn't start" % MAX_THREADS
	if ScriptReport.vm != null:
		ScriptReport.error(message, in_stg)
	else:   # the engine starts it (on_shot, on_burst...)
		ScriptReport.error_at(scripts[enemy], address, message, in_stg)
	return -1

# Resets the bullet behaviors (BRS)
func reset_behavior() -> void:
	var row := cur * CFG
	for k in range(BulletManager.CFG_OFFSET, used_cfg_end(row)):
		bullet_cfg[row + k] = BulletManager.DEFAULT_CFG[k]
	bullet_cfg[row + BulletManager.CFG_BOUNCE_EVENT] = 0
	bullet_cfg[row + BulletManager.CFG_NEAR] = 0
	bullet_cfg[row + BulletManager.CFG_VALUES] = 0
	bullet_cfg[row + BulletManager.CFG_TRAIL] = 0
	bullet_cfg[row + BulletManager.CFG_HP] = 0
	bullet_cfg[row + BulletManager.CFG_DEATH_EVENT] = 0
	bullet_cfg[row + BulletManager.CFG_TOUCH_GROUPS] = 0
	bullet_cfg[row + BulletManager.CFG_TOUCH_EVENT] = 0

# End of the used part of a bullet setup row
# Steps past CFG_STEP_COUNT must stay 0: keep it true if anything else writes steps
func used_cfg_end(row: int) -> int:
	return BulletManager.CFG_STEPS + bullet_cfg[row + BulletManager.CFG_STEP_COUNT] * BulletManager.STEP_SIZE

# Sets a bullet setting of the thread
func set_cfg(key: int, value: int) -> void:
	bullet_cfg[cur * CFG + key] = value

# Gets a bullet setting of the thread
func get_cfg(key: int) -> int:
	return bullet_cfg[cur * CFG + key]

# The bullet whose event a thread is, -1 if it's gone (or it isn't an event)
func source_bullet(thread: int) -> int:
	var b := t_src_bullet[thread]
	return b if b != -1 and bullet_manager.is_used[b] == 1 and bullet_manager.generation[b] == t_src_gen[thread] else -1

# The bullet an instruction of an event is about: 0 its own, 1 the one it
# touched (BTC). -1 if it's gone
func event_bullet(which: int) -> int:
	if which == 0:
		return source_bullet(cur)
	var b := t_other[cur]
	return b if b != -1 and bullet_manager.is_used[b] == 1 and bullet_manager.generation[b] == t_other_gen[cur] else -1

# What a touch event can read of the other bullet: 0 x, 1 y, 2 angle, 3 speed,
# 4 color, 5-8 the values it carries. Still there for two bullets that touched
# each other, if the first event removed one
func other_value(what: int) -> int:
	var b := t_other[cur]
	bullet_manager.fire_waiting()   # one could take its place
	if b == -1 or bullet_manager.generation[b] != t_other_gen[cur]:
		return 0
	match what:
		0: return bullet_manager.x_pos[b]
		1: return bullet_manager.y_pos[b]
		2: return bullet_manager.angle[b]
		3: return bullet_manager.speed[b]
		4: return bullet_manager.color[b]
	return bullet_manager.values[b * BulletManager.VALUE_COUNT + clampi(what - 5, 0, BulletManager.VALUE_COUNT - 1)]

# X the thread fires from (enemy or event bullet)
func origin_x(enemy: int) -> int:
	if t_from[cur]:
		return t_from_x[cur]
	return t_origin_x[cur] if t_has_origin[cur] else x_pos[enemy]

# Y the thread fires from (enemy or event bullet)
func origin_y(enemy: int) -> int:
	if t_from[cur]:
		return t_from_y[cur]
	return t_origin_y[cur] if t_has_origin[cur] else y_pos[enemy]

# ---------------------------------------------------------------------------
# Random (deterministic: xorshift, seeded in EnemyManager._init)
# ---------------------------------------------------------------------------

# Next random number (xorshift)
func next_random() -> int:
	rng_state ^= (rng_state << 13) & 0xFFFFFFFF
	rng_state ^= rng_state >> 17
	rng_state ^= (rng_state << 5) & 0xFFFFFFFF
	return rng_state

# What the state's hash counts (GameState.object_values): the scripts by their
# path, since their numbers depend on what was loaded before
func hash_value(name: String, value: Variant) -> Variant:
	match name:
		"scripts":
			return Array(value).map(ECLScripts.script_key)
		"stage_script", "next_stage":
			return ECLScripts.packed_key(value)
		"t_curve", "move_shape":
			var keys := Array(value)
			for at in range(Shape.SCRIPT, keys.size(), CURVE_SIZE):
				@warning_ignore("integer_division")
				var n := at / CURVE_SIZE
				if t_is_shape[n] == 1 if name == "t_curve" else move_mode[n] == Move.SHAPE:
					keys[at] = ECLScripts.script_key(keys[at])
				elif name == "move_shape":   # left by a move that's over: nothing reads it
					keys[at] = 0
			return keys
	return value

# Random number between low and high
func random_range(low: int, high: int) -> int:
	if high < low:
		var temp := low
		low = high
		high = temp
	return low + next_random() % (high - low + 1)

# ---------------------------------------------------------------------------
# Stopped time (STP): GameState and PlayerRules leave out what's stopped
# ---------------------------------------------------------------------------

# Stops time for everyone but `enemy` (the current thread's)
func stop_time(enemy: int, player_too: bool) -> void:
	time_stop = TimeStop.PLAYER_TOO if player_too else TimeStop.WORLD
	time_enemy = enemy
	time_thread = cur

# Time goes on
func resume_time() -> void:
	time_stop = TimeStop.OFF
	time_enemy = -1
	time_thread = -1

# Test for stopped time
func is_time_stopped() -> bool:
	return time_stop != TimeStop.OFF

# Test for a stopped player
func is_player_stopped() -> bool:
	return time_stop == TimeStop.PLAYER_TOO
