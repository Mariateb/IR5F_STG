extends RefCounted
class_name DialogueState

# ---------------------------------------------------------------------------
# What the characters say: the speech bubbles and the portraits (D
# instructions; Dialogue, say and show_portrait in an .ir5f script).
#
# say works in three ways:
#   - outside a dialogue, the bubble stays for a while and the script goes on
#   - in a dialogue (DLG 1 ... DLG 0), each line waits for the shoot key (or
#     its time), and nobody can shoot or be hit
#   - in one that isn't interactive (DLG 2 ... DLG 0), the lines follow each
#     other by themselves while the game goes on: no key passes them
#
# Game state (its own part of GameState): the shoot key is an input like the
# others, so replays and rollbacks see the same conversation. Drawn by
# DialogueRenderer.
# ---------------------------------------------------------------------------

# --- Tune here (frames) ---
const MIN_TIME := 10             # a line can't be passed sooner
const SKIP_DELAY := 30           # shoot held this long: the lines fly by...
const SKIP_EVERY := 6            # ...one every this many frames
const CHAT_TIME := 90            # a line that no key passes stays this long...
const CHAT_TIME_PER_LETTER := 2  # ...and this much more per letter

const MAX_BUBBLES := 6           # at once: more replaces the oldest
const SIDES := 2                 # portraits: 0 on the left, 1 on the right

# Who speaks: these, or an enemy's number (EnemyState.enemy_number)
const NOBODY := 0
const PLAYER := -1
# Only in a script (DSY, DPO): find_speaker turns them into a number
const BOSS := -2
const PARENT := -3
const SELF := -4

enum Mode { OFF, INTERACTIVE, ON_ITS_OWN }   # DLG
const NO_LIMIT := 0              # the time of a line that waits for the shoot key only

# --- The dialogue ---
var mode := Mode.OFF
var owner := -1                  # the enemy whose script runs it
var owner_task := 0              # and its thread (EnemyState.task_number): it ends with them
var hold_time := 0               # frames the shoot key has been held, since a press during the dialogue

# --- The bubbles ---
var text := PackedStringArray()              # "" = free
var speaker := PackedInt32Array()
var age := PackedInt32Array()
var time_left := PackedInt32Array()          # frames, NO_LIMIT = until the line is passed
var task := PackedInt32Array()               # the thread that said it (EnemyState.task_number)
var offset_x := PackedInt32Array()           # from where it would be (units)
var offset_y := PackedInt32Array()
var x_pos := PackedInt32Array()              # where its speaker is, or was (units)
var y_pos := PackedInt32Array()
var order := PackedInt32Array()              # the newest has the biggest
var last_order := 0

# --- A question (DCH): the answers, in the bubble of the thread that asks ---
var choices := PackedStringArray()
var asking_task := 0
var choice := 0                              # the one that's lit
var answer := 0                              # the last one taken

# --- The portraits, by side ---
var portrait := PackedInt32Array([-1, -1])           # number in AssetList.portraits, -1 = none
var portrait_speaker := PackedInt32Array([0, 0])
var portrait_face := PackedInt32Array([0, 0])

# Makes the bubbles
func _init() -> void:
	text.resize(MAX_BUBBLES)
	for array_name in ["speaker", "age", "time_left", "task", "offset_x", "offset_y", "x_pos", "y_pos", "order"]:
		var array: PackedInt32Array = get(array_name)
		array.resize(MAX_BUBBLES)
		set(array_name, array)

# ---------------------------------------------------------------------------
# Every frame
# ---------------------------------------------------------------------------

# One frame: the shoot key, the time of the bubbles, where the speakers are
func step(player: PlayerState, enemies: EnemyState) -> void:
	if mode != Mode.OFF:
		if enemies.is_used[owner] == 0 or enemies.find_task(owner, owner_task) == -1:
			end()
		else:
			step_line(player)
			answer = choice
	for side in SIDES:   # a portrait leaves with its character, unless the game is stopped for them
		if portrait[side] >= 0 and not stops_game() and portrait_speaker[side] != PLAYER and enemies.find_enemy(portrait_speaker[side]) == -1:
			portrait[side] = -1
	for b in MAX_BUBBLES:
		if text[b] == "":
			continue
		age[b] += 1
		if not follow_speaker(b, player, enemies) and not stops_game():
			text[b] = ""   # gone, and what it was saying with it
			continue
		if time_left[b] > 0:
			time_left[b] -= 1
			if time_left[b] == 0:
				text[b] = ""

# Passes the lines of the dialogue when shoot is pressed, or when it's held
# (their time: step)
func step_line(player: PlayerState) -> void:
	if player.pressed(PlayerState.IN_SHOT):
		hold_time = 1
	elif hold_time > 0 and player.held(PlayerState.IN_SHOT):
		hold_time += 1
	else:
		hold_time = 0   # still held from before the dialogue: it doesn't count
	if not stops_game():
		return
	if not choices.is_empty() and asking_task == owner_task:
		step_question(player)
		return
	for b in MAX_BUBBLES:
		if task[b] == owner_task and ((hold_time == 1 and age[b] >= MIN_TIME) or (hold_time >= SKIP_DELAY and age[b] >= SKIP_EVERY)):
			text[b] = ""

# The arrows choose an answer, the shoot key takes it (held from the line
# before, it doesn't count)
func step_question(player: PlayerState) -> void:
	if player.pressed(PlayerState.IN_UP) or player.pressed(PlayerState.IN_LEFT):
		choice = posmod(choice - 1, choices.size())
	elif player.pressed(PlayerState.IN_DOWN) or player.pressed(PlayerState.IN_RIGHT):
		choice = posmod(choice + 1, choices.size())
	var b := question_bubble()
	if b == -1 or (hold_time == 1 and age[b] >= MIN_TIME):
		if b != -1:
			text[b] = ""
		choices.clear()

# The bubble of the question, -1 if it's gone
func question_bubble() -> int:
	for b in MAX_BUBBLES:
		if text[b] != "" and task[b] == asking_task and not choices.is_empty():
			return b
	return -1

# Adds an answer to what this thread just said
func add_choice(p_text: String, p_task: int) -> void:
	if asking_task != p_task:
		choices.clear()
	if choices.is_empty():
		choice = 0
	asking_task = p_task
	choices.append(p_text)

# Test for a dialogue that the game waits for: no shots, no hits, no timer
func stops_game() -> bool:
	return mode == Mode.INTERACTIVE

# Notes where a speaker is. False if it's gone
func follow_speaker(b: int, player: PlayerState, enemies: EnemyState) -> bool:
	if speaker[b] == PLAYER:
		x_pos[b] = player.x_pos
		y_pos[b] = player.y_pos
		return true
	var enemy := enemies.find_enemy(speaker[b])
	if enemy == -1:
		return false
	x_pos[b] = enemies.x_pos[enemy]
	y_pos[b] = enemies.y_pos[enemy]
	return true

# ---------------------------------------------------------------------------
# What the scripts do
# ---------------------------------------------------------------------------

# Starts a dialogue, run by a thread of an enemy. An interactive one replaces
# the one there is, the other kind lets it finish
func start(p_mode: Mode, p_owner: int, p_task: int) -> void:
	if stops_game() and p_mode != Mode.INTERACTIVE:
		return
	mode = p_mode
	owner = p_owner
	owner_task = p_task
	hold_time = 0
	if stops_game():
		for b in MAX_BUBBLES:
			text[b] = ""

# Ends it: no more portraits, nor lines of its own
func end() -> void:
	for b in MAX_BUBBLES:
		if task[b] == owner_task:
			text[b] = ""
	for side in SIDES:
		portrait[side] = -1
	choices.clear()
	mode = Mode.OFF
	owner = -1
	owner_task = 0

# Says a line. time: frames it stays, 0 = its own. p_task: the thread that
# says it: a line of the dialogue, or someone else's
func say(who: int, p_text: String, face: int, time: int, p_offset: Vector2i, p_task: int, player: PlayerState, enemies: EnemyState) -> void:
	if who == NOBODY or p_text == "":
		return
	if p_task == asking_task:
		choices.clear()   # a question nobody answered in time
	var b := find_bubble(who)
	text[b] = p_text
	speaker[b] = who
	task[b] = p_task
	offset_x[b] = p_offset.x
	offset_y[b] = p_offset.y
	age[b] = 0
	if time > 0:
		time_left[b] = time
	elif stops_game() and p_task == owner_task:
		time_left[b] = NO_LIMIT
	else:
		time_left[b] = CHAT_TIME + CHAT_TIME_PER_LETTER * p_text.length()
	last_order += 1
	order[b] = last_order
	follow_speaker(b, player, enemies)
	var side := side_of(who)
	if side != -1:
		portrait_face[side] = face

# The bubble for a speaker: its own, a free one, or the oldest
func find_bubble(who: int) -> int:
	var oldest := 0
	var free := -1
	for b in MAX_BUBBLES:
		if text[b] == "":
			free = b
		elif speaker[b] == who:
			return b
		if order[b] < order[oldest]:
			oldest = b
	return free if free != -1 else oldest

# Test for a line this thread waits for: its own, or the dialogue that stops
# the game (then its own conversation goes on after it)
func is_waiting(p_task: int) -> bool:
	if stops_game() and p_task != owner_task:
		return true
	for b in MAX_BUBBLES:
		if text[b] != "" and task[b] == p_task:
			return true
	return false

# Shows a portrait: the player's on the left, the others' on the right
func show_portrait(who: int, number: int, face: int) -> void:
	if who == NOBODY or number < 0:
		return   # no portrait: the bubbles stay on the field
	var side := 0 if who == PLAYER else 1
	portrait[side] = number
	portrait_speaker[side] = who
	portrait_face[side] = face

# Hides someone's portrait
func hide_portrait(who: int) -> void:
	var side := side_of(who)
	if side != -1:
		portrait[side] = -1

# The side someone's portrait is on, -1 if it isn't shown
func side_of(who: int) -> int:
	for side in SIDES:
		if portrait[side] >= 0 and portrait_speaker[side] == who:
			return side
	return -1
