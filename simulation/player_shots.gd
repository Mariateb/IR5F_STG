extends RefCounted
class_name PlayerShots

# ---------------------------------------------------------------------------
# The player's shots: a small pool, like the bullets (slot i of every array),
# and the player's two script threads (PlayerScript; their state below):
# SHOT_THREAD runs the shot type's script while the shot button is held,
# BOMB_THREAD the bomb's script while a bomb lasts. PlayerRules runs them
# (run_shot() before the enemies move, run_bomb() after) and calls step(),
# which moves the shots and hits enemies, and the bullets that have HP (BHP).
# Each shot carries its own sprite, speed, damage, hitbox and homing, all
# set by the script when it fires.
# All game state (snapshot, state hash).
# ---------------------------------------------------------------------------

const MAX_SHOTS := 512
const MARGIN := 32 * GameBoard.UNIT   # removed this far outside the field
const BEAM_LENGTH := 640 * GameBoard.UNIT   # out of the field from anywhere in it
const BULLET_REACH := 6 * GameBoard.UNIT   # a bullet with HP is this much bigger for the shots than for the player
# Grid to find the bullets near a shot: cells, and how far it goes around the field
const CELL := 32 * GameBoard.UNIT
const GRID_MARGIN := 2 * CELL
const GRID_SIZE := 32                      # cells a side

# --- The pool ---
var is_used: PackedByteArray
var sprite: PackedInt32Array      # number in the character's sprites
var x_pos: PackedInt32Array
var y_pos: PackedInt32Array
var angle: PackedInt32Array
var speed: PackedInt32Array       # units per frame
var damage: PackedInt32Array
var radius: PackedInt32Array      # units
var age: PackedInt32Array
var home_delay: PackedInt32Array  # -1 = flies straight (see HOM in PlayerScript)
var home_ease: PackedInt32Array
var home_turn: PackedInt32Array
var home_growth: PackedInt32Array
var home_ramp: PackedInt32Array
var size: PackedInt32Array        # 256 = the sprite's size (SSZ)
var pierce: PackedInt32Array      # frames between hits when it goes through enemies, 0 = gone on its first hit (PRC)
var hit_wait: PackedInt32Array    # piercing: frames until it can hit again
var clears: PackedInt32Array      # radius of bullets it clears as it flies, 0 = none (SCL)
var accel: PackedInt32Array       # units per frame, every frame (ACC)
var top_speed: PackedInt32Array   # 0 = no limit
var accel_frames: PackedInt32Array   # how long it lasts, -1 = forever
var turn: PackedInt32Array        # angle per frame (TRN)
var turn_frames: PackedInt32Array
var gravity_x: PackedInt32Array   # as the bullets' (GRV): added to the fall, in GRAVITY_SHIFT ths of a unit
var gravity_y: PackedInt32Array
var fall_x: PackedInt32Array
var fall_y: PackedInt32Array
var walls: PackedInt32Array       # the edges it bounces on or wraps around (WLL)
var bounces: PackedInt32Array     # how many more times
var wraps: PackedInt32Array
var blast: PackedInt32Array       # radius of its explosion, 0 = an ordinary shot (EXP)
var blast_near: PackedInt32Array  # explodes this close to an enemy's center
var beam: PackedInt32Array        # a beam: frames left, 0 = not one (BEM)
var holder: PackedInt32Array      # a beam stays on this option, -1 = the player
var held_x: PackedInt32Array      # ...this far from it
var held_y: PackedInt32Array
var reach: PackedInt32Array       # how long the beam is now
var from_bomb: PackedByteArray    # fired by the bomb script: gone when the bomb ends
const PER_SHOT := ["is_used", "sprite", "x_pos", "y_pos", "angle", "speed", "damage", "radius", "age",
		"home_delay", "home_ease", "home_turn", "home_growth", "home_ramp", "size", "pierce", "hit_wait", "clears", "accel", "top_speed",
		"accel_frames", "turn", "turn_frames", "gravity_x", "gravity_y", "fall_x", "fall_y", "walls", "bounces", "wraps", "blast", "blast_near", "beam", "holder", "held_x", "held_y", "reach", "from_bomb"]

# --- The script threads (index: SHOT_THREAD, BOMB_THREAD) ---
const SHOT_THREAD := 0
const BOMB_THREAD := 1
const THREADS := 2
const HOMING_SIZE := 5             # HOM: delay (-1 off), ease, turn, growth, ramp
const HOMING_OFF := [-1, 6, 64, 16, 6]
var script_pc := PackedInt32Array([0, 0])          # next instruction
var script_wait := PackedInt32Array([0, 0])        # frames left of a PAU
var script_time := PackedInt32Array([0, 0])        # frames since the script started ($T)
var script_running := PackedByteArray([0, 0])      # shot: the button was held last frame; bomb: still running
var script_vars := PackedInt32Array()              # PlayerScript.VAR_COUNT per thread (locals, then the built-ins)
var script_loop_start := PackedInt32Array()        # LOOP_DEPTH open REP blocks per thread: first instruction
var script_loop_left := PackedInt32Array()         # and repetitions left (0 = forever)
var script_loop_depth := PackedInt32Array([0, 0])
var script_homing := PackedInt32Array()            # HOMING_SIZE per thread: HOM for the thread's next shots
# SSZ size, PRC frames, SCL radius, ACC accel and max speed, EXP radius and near,
# ACC frames, TRN turn and frames, GRV strength and angle, WLL walls, bounces and wraps, BEM frames
const LOOK_SIZE := 16
const LOOK_DEFAULT := [256, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1024, 0, 0, 0, 0]
var script_look := PackedInt32Array()              # LOOK_SIZE per thread: for the thread's next shots

var fired := 0   # shots fired this frame (for the sound; per-frame output, NOT_STATE)
# Explosions of a bomb's shots this frame: x, y, radius each (PlayerRules clears the bullets
# there, the effects draw them; per-frame output, NOT_STATE)
var explosions := PackedInt32Array()
# The same for the shot type's: they clear nothing (per-frame output, NOT_STATE)
var bursts := PackedInt32Array()
# Bullets hit this frame: x, y, 1 if it was shot down (PlayerRules scores them,
# the effects show them; per-frame output, NOT_STATE)
var bullet_hits := PackedInt32Array()

# Makes the shot pool
func _init() -> void:
	for array_name in PER_SHOT:
		var array = get(array_name)
		array.resize(MAX_SHOTS)
		set(array_name, array)
	script_vars.resize(THREADS * PlayerScript.VAR_COUNT)
	script_loop_start.resize(THREADS * PlayerScript.LOOP_DEPTH)
	script_loop_left.resize(THREADS * PlayerScript.LOOP_DEPTH)
	script_homing.resize(THREADS * HOMING_SIZE)
	script_look.resize(THREADS * LOOK_SIZE)
	for t in THREADS:
		restart_script(t)
	script_running.fill(0)

# Fires one shot, with thread t's homing, size, piercing and clearing;
# returns its slot, -1 if the pool is full or the sprite doesn't exist.
# p_radius 0 = the sprite's own (both grow with the size)
@warning_ignore("integer_division")
func spawn(c: Character, t: int, p_sprite: int, x: int, y: int, p_angle: int, p_speed: int, p_damage: int, p_radius: int) -> int:
	if p_sprite < 0 or p_sprite >= c.sprites.size():
		return -1
	var slot := is_used.find(0)
	if slot == -1:
		return -1
	is_used[slot] = 1
	sprite[slot] = p_sprite
	x_pos[slot] = x
	y_pos[slot] = y
	angle[slot] = p_angle & GameBoard.ANGLE_MASK
	speed[slot] = p_speed
	damage[slot] = p_damage
	var look := t * LOOK_SIZE
	size[slot] = maxi(script_look[look], 1)
	@warning_ignore("integer_division")
	radius[slot] = (p_radius if p_radius > 0 else c.sprite_radius[p_sprite]) * size[slot] / 256
	pierce[slot] = maxi(script_look[look + 1], 0)
	hit_wait[slot] = 0
	clears[slot] = maxi(script_look[look + 2], 0)
	accel[slot] = script_look[look + 3]
	top_speed[slot] = maxi(script_look[look + 4], 0)
	blast[slot] = maxi(script_look[look + 5], 0)
	blast_near[slot] = maxi(script_look[look + 6], 0)
	accel_frames[slot] = script_look[look + 7] if script_look[look + 7] > 0 else -1
	turn[slot] = script_look[look + 8]
	turn_frames[slot] = script_look[look + 9] if script_look[look + 9] > 0 else -1
	gravity_x[slot] = Math.icos(script_look[look + 11]) * script_look[look + 10] / BulletManager.GRAVITY_SHIFT
	gravity_y[slot] = Math.isin(script_look[look + 11]) * script_look[look + 10] / BulletManager.GRAVITY_SHIFT
	fall_x[slot] = 0
	fall_y[slot] = 0
	walls[slot] = script_look[look + 12]
	bounces[slot] = maxi(script_look[look + 13], 0)
	wraps[slot] = maxi(script_look[look + 14], 0) if bounces[slot] == 0 else 0
	beam[slot] = maxi(script_look[look + 15], 0)
	reach[slot] = 0
	from_bomb[slot] = int(t == BOMB_THREAD)
	age[slot] = 0
	var h := t * HOMING_SIZE
	home_delay[slot] = script_homing[h]
	home_ease[slot] = maxi(script_homing[h + 1], 1)
	home_turn[slot] = script_homing[h + 2]
	home_growth[slot] = script_homing[h + 3]
	home_ramp[slot] = maxi(script_homing[h + 4], 1)
	fired += 1
	return slot

# Keeps the shot just fired on the player or on option k, if it's a beam
func hold(slot: int, k: int, x: int, y: int) -> void:
	if slot != -1 and beam[slot] > 0:
		holder[slot] = k
		held_x[slot] = x
		held_y[slot] = y

# Removes the shot type's beams (the button was released)
func stop_beams() -> void:
	var i := is_used.find(1)
	while i != -1:
		if beam[i] > 0 and from_bomb[i] == 0:
			is_used[i] = 0
		i = is_used.find(1, i + 1)

# ---------------------------------------------------------------------------
# The scripts
# ---------------------------------------------------------------------------

# Runs the shot script for this frame (shooting: the button is held and the
# player can shoot). Returns the shots fired
func run_shot(p: PlayerState, rules: PlayerRules, shooting: bool) -> int:
	fired = 0
	var t := SHOT_THREAD
	if script_wait[t] > 0:
		script_wait[t] -= 1
	if not shooting:
		if script_running[t]:
			restart_script(t)
			stop_beams()
		return 0
	script_running[t] = 1
	if script_wait[t] == 0:
		execute(p, rules, t, p.character.shot_script, true)
	script_time[t] += 1
	return fired

# Starts the bomb script (when a bomb is used)
func start_bomb() -> void:
	restart_script(BOMB_THREAD)
	script_wait[BOMB_THREAD] = 0
	script_running[BOMB_THREAD] = 1

# Runs the bomb script for this frame, while it runs (bombing: the bomb isn't
# over; when it is, the script stops wherever it is)
func run_bomb(p: PlayerState, rules: PlayerRules, bombing: bool) -> void:
	var t := BOMB_THREAD
	if not bombing:
		explode_all(rules.enemies)
		if p.character.bomb_script.end_address != -1:
			script_pc[t] = p.character.bomb_script.end_address
			script_loop_depth[t] = 0
			script_wait[t] = 0
			execute(p, rules, t, p.character.bomb_script, false)
		stop_bomb()   # also when the script ended before the bomb
		return
	if not script_running[t]:
		return
	if script_wait[t] > 0:
		script_wait[t] -= 1
	if script_wait[t] == 0:
		execute(p, rules, t, p.character.bomb_script, false)
	script_time[t] += 1

# Stops the bomb where it is: its script, and its shots vanish
func stop_bomb() -> void:
	script_running[BOMB_THREAD] = 0
	var i := from_bomb.find(1)
	while i != -1:
		from_bomb[i] = 0
		is_used[i] = 0
		i = from_bomb.find(1, i + 1)

# Thread t back to the top: variables 0, homing off, normal shots (a PAU in
# progress goes on)
func restart_script(t: int) -> void:
	script_running[t] = 0
	script_pc[t] = 0
	script_time[t] = 0
	script_loop_depth[t] = 0
	for v in PlayerScript.VAR_COUNT:
		script_vars[t * PlayerScript.VAR_COUNT + v] = 0
	for k in HOMING_SIZE:
		script_homing[t * HOMING_SIZE + k] = HOMING_OFF[k]
	for k in LOOK_SIZE:
		script_look[t * LOOK_SIZE + k] = LOOK_DEFAULT[k]

# Runs thread t's instructions until a PAU, or its end: a shot script goes
# back to the top (once a frame at most: looping), a bomb script stops
func execute(p: PlayerState, rules: PlayerRules, t: int, s: PlayerScript, looping: bool) -> void:
	var c := p.character
	var code := s.code
	var base := t * PlayerScript.VAR_COUNT
	var lbase := t * PlayerScript.LOOP_DEPTH
	# The thread's variables, as a copy the instructions read (written through
	# script_vars, then copied again: a local copy of a packed array doesn't
	# write back)
	script_vars[base + PlayerScript.VAR_FOCUS] = int(p.is_focus)
	script_vars[base + PlayerScript.VAR_POWER] = p.power
	script_vars[base + PlayerScript.VAR_OPTIONS] = p.option_count()
	script_vars[base + PlayerScript.VAR_T] = script_time[t]
	var vars := script_vars.slice(base, base + PlayerScript.VAR_COUNT)
	var pc := script_pc[t]
	var from_top := pc == 0   # already ran from the top this frame
	var steps := 0
	var loop_at := code.size()   # once it has run for long: the first instruction it goes back to
	while true:
		if pc >= code.size():
			pc = 0
			script_loop_depth[t] = 0
			if not looping:
				script_running[t] = 0
				break
			# Back to the top at once, but only once a frame (a script
			# without PAU fires once a frame)
			if from_top:
				script_wait[t] = 1
				break
			from_top = true
			continue
		steps += 1
		if steps > PlayerScript.LOOP_WATCHED_FROM:
			loop_at = mini(loop_at, pc)
		if steps > PlayerScript.MAX_STEPS_PER_FRAME:
			for d in script_loop_depth[t]:
				if script_loop_start[lbase + d] == loop_at:
					loop_at -= 1   # its REP is the instruction before
					break
			s.error(loop_at, "more than %d instructions in one frame (a loop without PAU?), stopped" % PlayerScript.MAX_STEPS_PER_FRAME, "this loop never waits: put a wait(...) in it")
			script_wait[t] = 1
			break
		var op := code[pc] & 255
		match op:
			PlayerScript.Op.SET:
				script_vars[base + code[pc + 1]] = s.arg(pc, 1, vars)
				vars = script_vars.slice(base, base + PlayerScript.VAR_COUNT)
			PlayerScript.Op.SHT:
				var x := s.arg(pc, 1, vars)
				var y := s.arg(pc, 2, vars)
				hold(spawn(c, t, s.arg(pc, 0, vars), p.x_pos + x, p.y_pos + y,
						s.arg(pc, 3, vars), s.arg(pc, 4, vars), s.arg(pc, 5, vars), s.arg(pc, 6, vars)), -1, x, y)
			PlayerScript.Op.SHO:
				var k := s.arg(pc, 0, vars)
				if k >= 0 and k < p.option_count():
					var at := p.option_position(k)
					var x := s.arg(pc, 2, vars)
					var y := s.arg(pc, 3, vars)
					hold(spawn(c, t, s.arg(pc, 1, vars), at.x + x, at.y + y,
							s.arg(pc, 4, vars), s.arg(pc, 5, vars), s.arg(pc, 6, vars), s.arg(pc, 7, vars)), k, x, y)
			PlayerScript.Op.HOM:
				for i in HOMING_SIZE:
					script_homing[t * HOMING_SIZE + i] = s.arg(pc, i, vars)
			PlayerScript.Op.PAU:
				var frames := s.arg(pc, 0, vars)
				pc += PlayerScript.SIZE[op]
				if frames > 0:
					script_wait[t] = frames
					break
				continue
			PlayerScript.Op.JMP:
				if s.arg(pc, 1, vars) != 0:
					pc = code[pc + 1]
					continue
			PlayerScript.Op.REP:
				var count := s.arg(pc, 0, vars)
				var body: int = pc + PlayerScript.SIZE[op]
				if code[pc + 3] == 0 and count <= 0:
					pc = code[pc + 2]
					continue
				# A loop entered again (jumped back to its REP) reuses its level
				var depth := script_loop_depth[t]
				for d in script_loop_depth[t]:
					if script_loop_start[lbase + d] == body:
						depth = d
						break
				if depth >= PlayerScript.LOOP_DEPTH:
					s.error(pc, "REP blocks more than %d deep, stopped" % PlayerScript.LOOP_DEPTH, "loops more than %d deep in each other: it stops here" % PlayerScript.LOOP_DEPTH)
					script_wait[t] = 1
					break
				script_loop_start[lbase + depth] = body
				script_loop_left[lbase + depth] = 0 if code[pc + 3] == 1 else count
				script_loop_depth[t] = depth + 1
				pc = body
				continue
			PlayerScript.Op.END:
				if script_loop_depth[t] == 0:
					s.error(pc, "END reached outside its REP (jumped into a loop?)")
					script_wait[t] = 1
					break
				var d := lbase + script_loop_depth[t] - 1
				var left := script_loop_left[d]
				if left == 0:
					pc = script_loop_start[d]
					continue
				left -= 1
				if left > 0:
					script_loop_left[d] = left
					pc = script_loop_start[d]
					continue
				script_loop_depth[t] -= 1
			# Bomb tools
			PlayerScript.Op.CLR:
				rules.clear_around(s.arg(pc, 0, vars))
			PlayerScript.Op.DMG:
				var amount := s.arg(pc, 0, vars)
				var boss := s.arg(pc, 1, vars)
				rules.damage_around(amount, amount if boss < 0 else boss, s.arg(pc, 2, vars))
			PlayerScript.Op.INV:
				p.invincible = maxi(p.invincible, s.arg(pc, 0, vars))
			PlayerScript.Op.COL:
				p.collect_timer = maxi(p.collect_timer, s.arg(pc, 0, vars))
			PlayerScript.Op.SSZ:
				script_look[t * LOOK_SIZE] = s.arg(pc, 0, vars)
			PlayerScript.Op.PRC:
				script_look[t * LOOK_SIZE + 1] = s.arg(pc, 0, vars)
			PlayerScript.Op.SCL:
				script_look[t * LOOK_SIZE + 2] = s.arg(pc, 0, vars)
			PlayerScript.Op.ACC:
				script_look[t * LOOK_SIZE + 3] = s.arg(pc, 0, vars)
				script_look[t * LOOK_SIZE + 4] = s.arg(pc, 1, vars)
				script_look[t * LOOK_SIZE + 7] = s.arg(pc, 2, vars)
			PlayerScript.Op.TRN:
				script_look[t * LOOK_SIZE + 8] = s.arg(pc, 0, vars)
				script_look[t * LOOK_SIZE + 9] = s.arg(pc, 1, vars)
			PlayerScript.Op.GRV:
				script_look[t * LOOK_SIZE + 10] = s.arg(pc, 0, vars)
				script_look[t * LOOK_SIZE + 11] = s.arg(pc, 1, vars)
			PlayerScript.Op.WLL:
				for k in 3:
					script_look[t * LOOK_SIZE + 12 + k] = s.arg(pc, k, vars)
			PlayerScript.Op.BEM:
				script_look[t * LOOK_SIZE + 15] = s.arg(pc, 0, vars)
			PlayerScript.Op.EXP:
				script_look[t * LOOK_SIZE + 5] = s.arg(pc, 0, vars)
				script_look[t * LOOK_SIZE + 6] = s.arg(pc, 1, vars)
			PlayerScript.Op.SFX:
				rules.enemies.play_sound(s.arg(pc, 0, vars), s.arg(pc, 1, vars), s.arg(pc, 2, vars), s.arg(pc, 3, vars))
		pc += PlayerScript.SIZE[op]
	script_pc[t] = pc

# ---------------------------------------------------------------------------
# Moving and hitting
# ---------------------------------------------------------------------------

# What BulletCore.shots_step finds, in the order step_gd would do it (the same
# in bullet_core.cpp): (kind, slot, amount) for each
enum Found { HIT, BEAM, BURST, EXPLOSION }

# Moves every shot and hits enemies. Returns the damage dealt this frame.
# BulletCore moves them and finds what they touch; the damage is done here. Not
# with bullets that can be shot down around: each hit changes the next ones
func step(enemies: EnemyManager, p: PlayerState) -> int:
	explosions.clear()
	bursts.clear()
	bullet_hits.clear()
	var bullets := enemies.bullet_manager
	var grid := make_bullet_grid(bullets)
	if is_used.find(1) == -1:
		return 0
	var targets := list_targets(enemies)
	if not bullets.use_core or BulletManager.CORE_VERSION < BulletManager.CORE_SHOTS or not grid.is_empty():
		return step_gd(enemies, p, targets, grid)
	var found: PackedInt32Array = ClassDB.class_call_static(&"BulletCore", &"shots_step", self, enemies, targets,
			EnemyState.Role.ENEMY, MARGIN, Math.sin_table, Math.atan_table, BulletManager.CORE_CONSTANTS)
	var dealt := 0
	for k in range(0, found.size(), 3):
		var slot := found[k + 1]
		match found[k]:
			Found.HIT:
				enemies.damage(slot, found[k + 2])
				dealt += found[k + 2]
			Found.BEAM:
				dealt += step_beam(slot, enemies, targets, p)
			Found.BURST:
				bursts.append_array([x_pos[slot], y_pos[slot], blast[slot]])
			Found.EXPLOSION:
				explosions.append_array([x_pos[slot], y_pos[slot], blast[slot]])
	return dealt

# (GDSCRIPT TWIN) of BulletCore.shots_step, and what it finds done at once.
# Speed: the enemies that can be shot are listed once per frame (instead of
# every shot checking all MAX_ENEMIES slots), and free shot slots are skipped
# with find() (native) instead of a GDScript loop over the whole pool.
@warning_ignore("integer_division")
func step_gd(enemies: EnemyManager, p: PlayerState, targets: PackedInt32Array, grid: Dictionary) -> int:
	var bullets := enemies.bullet_manager
	var ex := enemies.x_pos
	var ey := enemies.y_pos
	var er := enemies.radius
	var dealt := 0
	var sines := Math.sin_table
	var i := is_used.find(1)
	while i != -1:
		age[i] += 1
		if beam[i] > 0:
			dealt += step_beam(i, enemies, targets, p)
			i = is_used.find(1, i + 1)
			continue
		var chasing := false
		if home_delay[i] >= 0 and age[i] > home_delay[i] and not targets.is_empty():
			chasing = home(i, enemies, targets, ex, ey)
		if turn[i] != 0 and turn_frames[i] != 0 and not chasing:
			angle[i] = (angle[i] + turn[i]) & GameBoard.ANGLE_MASK
			if turn_frames[i] > 0:
				turn_frames[i] -= 1
		if accel[i] != 0 and accel_frames[i] != 0:
			if accel_frames[i] > 0:
				accel_frames[i] -= 1
			if chasing or home_delay[i] < 0:
				speed[i] = maxi(speed[i] + accel[i], 0)
				if top_speed[i] > 0:
					speed[i] = mini(speed[i], top_speed[i])
			elif age[i] > home_delay[i]:
				speed[i] = maxi(speed[i] - absi(accel[i]), 0)   # nothing to chase: stops and waits there
		# Math.velocity, inline (same integer math)
		var a := angle[i]
		var v := speed[i]
		var from_x := x_pos[i]
		var from_y := y_pos[i]
		x_pos[i] += sines[(a + GameBoard.QUARTER_TURN) & GameBoard.ANGLE_MASK] * v / GameBoard.TRIG_SCALE
		y_pos[i] += sines[a & GameBoard.ANGLE_MASK] * v / GameBoard.TRIG_SCALE
		if gravity_x[i] != 0 or gravity_y[i] != 0:
			fall_x[i] += gravity_x[i]
			fall_y[i] += gravity_y[i]
			x_pos[i] += fall_x[i] / BulletManager.GRAVITY_SHIFT
			y_pos[i] += fall_y[i] / BulletManager.GRAVITY_SHIFT
		if bounces[i] > 0:
			bounce(i, x_pos[i] - from_x, y_pos[i] - from_y)
		elif wraps[i] > 0 and wrap_around(i):
			from_x = x_pos[i]   # it didn't cross the field
			from_y = y_pos[i]
		# The first enemy (lowest slot) touching it, like EnemyControl.enemy_at
		# (a piercing shot waiting between hits touches nothing)
		var r := radius[i]
		var target := -1
		var hit_bullet := -1
		if blast[i] > 0:
			# Explodes at an enemy's center (a fast one can't jump over it)
			var near := maxi(blast_near[i], v)
			for e in targets:
				var ddx := ex[e] - x_pos[i]
				var ddy := ey[e] - y_pos[i]
				if ddx * ddx + ddy * ddy <= near * near:
					dealt += explode(i, enemies, targets)
					break
			if is_used[i] == 0:
				i = is_used.find(1, i + 1)
				continue
		elif hit_wait[i] > 0:
			hit_wait[i] -= 1
		else:
			if not grid.is_empty():
				hit_bullet = find_bullet(i, from_x, from_y, bullets, grid)
			if hit_bullet == -1:
				for e in targets:
					var ddx := ex[e] - x_pos[i]
					var ddy := ey[e] - y_pos[i]
					var reach := er[e] + r
					if ddx * ddx + ddy * ddy <= reach * reach:
						target = e
						break
		if target != -1 or hit_bullet != -1:
			if hit_bullet != -1:
				var at_x := bullets.x_pos[hit_bullet]
				var at_y := bullets.y_pos[hit_bullet]
				bullet_hits.append_array([at_x, at_y, int(bullets.damage_bullet(hit_bullet, damage[i]))])
			else:
				enemies.damage(target, damage[i])
			dealt += damage[i]
			if pierce[i] > 0:
				hit_wait[i] = pierce[i] - 1   # goes on, hits again after PRC frames
			else:
				is_used[i] = 0
				from_bomb[i] = 0
				i = is_used.find(1, i + 1)
				continue
		if x_pos[i] < -MARGIN or x_pos[i] > GameBoard.FIELD_WIDTH + MARGIN or y_pos[i] < -MARGIN or y_pos[i] > GameBoard.FIELD_HEIGHT + MARGIN:
			is_used[i] = 0
			from_bomb[i] = 0
		i = is_used.find(1, i + 1)
	return dealt

# Keeps beam i on what holds it, and hits everything in it. Returns the
# damage dealt
@warning_ignore("integer_division")
func step_beam(i: int, enemies: EnemyManager, targets: PackedInt32Array, p: PlayerState) -> int:
	if holder[i] >= p.option_count() or not p.is_playing():
		is_used[i] = 0   # its option is gone
		from_bomb[i] = 0
		return 0
	var from := p.option_position(holder[i]) if holder[i] >= 0 else Vector2i(p.x_pos, p.y_pos)
	x_pos[i] = from.x + held_x[i]
	y_pos[i] = from.y + held_y[i]
	reach[i] = BEAM_LENGTH
	if from_bomb[i] == 0 and enemies.terrain.has_solid(enemies):
		reach[i] = enemies.terrain.beam_reach(x_pos[i], y_pos[i], angle[i], BEAM_LENGTH, enemies)
	var dealt := 0
	if hit_wait[i] > 0:
		hit_wait[i] -= 1
	else:
		for e in targets:
			if is_in_beam(i, enemies.x_pos[e], enemies.y_pos[e], enemies.radius[e]):
				enemies.damage(e, damage[i])
				dealt += damage[i]
		var bullets := enemies.bullet_manager
		for b in bullets.list_shootable():
			if bullets.is_used[b] == 1 and is_in_beam(i, bullets.x_pos[b], bullets.y_pos[b], bullet_size(bullets, b)):
				var at_x := bullets.x_pos[b]
				var at_y := bullets.y_pos[b]
				bullet_hits.append_array([at_x, at_y, int(bullets.damage_bullet(b, damage[i]))])
				dealt += damage[i]
		if dealt > 0:
			hit_wait[i] = maxi(pierce[i], 1) - 1
	beam[i] -= 1
	if beam[i] == 0:
		is_used[i] = 0
		from_bomb[i] = 0
	return dealt

# True if a circle touches beam i
@warning_ignore("integer_division")
func is_in_beam(i: int, x: int, y: int, size_of: int) -> bool:
	var dx := x - x_pos[i]
	var dy := y - y_pos[i]
	var c := Math.icos(angle[i])
	var s := Math.isin(angle[i])
	var along := (dx * c + dy * s) / GameBoard.TRIG_SCALE
	var aside := absi(dx * s - dy * c) / GameBoard.TRIG_SCALE
	return along >= -size_of and along <= reach[i] + size_of and aside <= size_of + radius[i]

# Bounces a shot that goes out of the field by an edge it bounces on
@warning_ignore("integer_division")
func bounce(i: int, by_x: int, by_y: int) -> void:
	var hit := false
	var left: bool = walls[i] & BulletState.WALL_LEFT and x_pos[i] < 0 and by_x < 0
	var top: bool = walls[i] & BulletState.WALL_TOP and y_pos[i] < 0 and by_y < 0
	if left or (walls[i] & BulletState.WALL_RIGHT and x_pos[i] > GameBoard.FIELD_WIDTH and by_x > 0):
		x_pos[i] = (0 if left else 2 * GameBoard.FIELD_WIDTH) - x_pos[i]
		angle[i] = (GameBoard.ANGLE_UNIT / 2 - angle[i]) & GameBoard.ANGLE_MASK
		fall_x[i] = -fall_x[i]
		hit = true
	if top or (walls[i] & BulletState.WALL_BOTTOM and y_pos[i] > GameBoard.FIELD_HEIGHT and by_y > 0):
		y_pos[i] = (0 if top else 2 * GameBoard.FIELD_HEIGHT) - y_pos[i]
		angle[i] = -angle[i] & GameBoard.ANGLE_MASK
		fall_y[i] = -fall_y[i]
		hit = true
	if hit:
		bounces[i] -= 1

# Brings a shot that left the field back on the other side. True if it did
func wrap_around(i: int) -> bool:
	var r := mini(radius[i], MARGIN)
	var from := Vector2i(x_pos[i], y_pos[i])
	if walls[i] & BulletState.WALL_LEFT and x_pos[i] < -r:
		x_pos[i] += GameBoard.FIELD_WIDTH + 2 * r
	elif walls[i] & BulletState.WALL_RIGHT and x_pos[i] > GameBoard.FIELD_WIDTH + r:
		x_pos[i] -= GameBoard.FIELD_WIDTH + 2 * r
	if walls[i] & BulletState.WALL_TOP and y_pos[i] < -r:
		y_pos[i] += GameBoard.FIELD_HEIGHT + 2 * r
	elif walls[i] & BulletState.WALL_BOTTOM and y_pos[i] > GameBoard.FIELD_HEIGHT + r:
		y_pos[i] -= GameBoard.FIELD_HEIGHT + 2 * r
	if from == Vector2i(x_pos[i], y_pos[i]):
		return false
	wraps[i] -= 1
	return true

# Where a shot is going, with its fall (for drawing it)
@warning_ignore("integer_division")
func flight_angle(i: int) -> int:
	if fall_x[i] == 0 and fall_y[i] == 0:
		return angle[i]
	var v := Math.velocity(angle[i], speed[i])
	return Math.iatan2(v.x + fall_x[i] / BulletManager.GRAVITY_SHIFT, v.y + fall_y[i] / BulletManager.GRAVITY_SHIFT)

# The bullets with HP, by the cells of the field they touch: cell -> bullets.
# Empty if there are none
@warning_ignore("integer_division")
func make_bullet_grid(bullets: BulletManager) -> Dictionary:
	var grid := {}
	for b in bullets.list_shootable():
		var r := bullet_size(bullets, b)
		for cx in range(cell_of(bullets.x_pos[b] - r), cell_of(bullets.x_pos[b] + r) + 1):
			for cy in range(cell_of(bullets.y_pos[b] - r), cell_of(bullets.y_pos[b] + r) + 1):
				var cell := cx * GRID_SIZE + cy
				if not grid.has(cell):
					grid[cell] = []
				grid[cell].append(b)
	return grid

# How close to a bullet's center counts as hitting it (units)
@warning_ignore("integer_division")
func bullet_size(bullets: BulletManager, b: int) -> int:
	return bullets.radius[b] * bullets.scale[b] / BulletState.NORMAL_SCALE + BULLET_REACH

# Column or row of the grid for an x or a y
@warning_ignore("integer_division")
func cell_of(position: int) -> int:
	return clampi((position + GRID_MARGIN) / CELL, 0, GRID_SIZE - 1)

# The first bullet with HP on the way of shot i, which just came from from_x
# from_y (a fast shot can't jump over a small bullet), -1 if there is none
@warning_ignore("integer_division")
func find_bullet(i: int, from_x: int, from_y: int, bullets: BulletManager, grid: Dictionary) -> int:
	var step_x := x_pos[i] - from_x
	var step_y := y_pos[i] - from_y
	var length2 := maxi(step_x * step_x + step_y * step_y, 1)
	var r := radius[i]
	var best := -1
	var best_along := 0
	for cx in range(cell_of(mini(from_x, x_pos[i]) - r), cell_of(maxi(from_x, x_pos[i]) + r) + 1):
		for cy in range(cell_of(mini(from_y, y_pos[i]) - r), cell_of(maxi(from_y, y_pos[i]) + r) + 1):
			for b: int in grid.get(cx * GRID_SIZE + cy, []):
				if bullets.is_used[b] == 0:
					continue   # shot down by another shot this frame
				# Where the shot was the closest to it: along / length2 of its way
				var to_x := bullets.x_pos[b] - from_x
				var to_y := bullets.y_pos[b] - from_y
				var along := clampi(to_x * step_x + to_y * step_y, 0, length2)
				var ddx := to_x - step_x * along / length2
				var ddy := to_y - step_y * along / length2
				var reach := bullet_size(bullets, b) + r
				if ddx * ddx + ddy * ddy <= reach * reach and (best == -1 or along < best_along or (along == best_along and b < best)):
					best = b
					best_along = along
	return best

# Turns homing shot i toward the nearest enemy inside the field, a little
# each frame (see HOM in PlayerScript). False if there is none
@warning_ignore("integer_division")
func home(i: int, enemies: EnemyManager, targets: PackedInt32Array, ex: PackedInt32Array, ey: PackedInt32Array) -> bool:
	var best := -1
	var best_d2 := 0
	for e in targets:
		if not enemies.role[e] == EnemyState.Role.ENEMY:   # objects aren't chased
			continue
		# Only enemies inside the field (no chasing what hasn't come in yet)
		if ex[e] < 0 or ex[e] > GameBoard.FIELD_WIDTH or ey[e] < 0 or ey[e] > GameBoard.FIELD_HEIGHT:
			continue
		var ddx := (ex[e] - x_pos[i]) / GameBoard.UNIT
		var ddy := (ey[e] - y_pos[i]) / GameBoard.UNIT
		var d2 := ddx * ddx + ddy * ddy
		if best == -1 or d2 < best_d2:
			best = e
			best_d2 = d2
	if best == -1:
		return false
	var target := Math.iatan2(ex[best] - x_pos[i], ey[best] - y_pos[i])
	var diff := ((target - angle[i] + GameBoard.ANGLE_UNIT / 2) & GameBoard.ANGLE_MASK) - GameBoard.ANGLE_UNIT / 2
	var flying := age[i] - home_delay[i]
	var ease := maxi(home_ease[i] - flying / home_ramp[i], 1)
	var cap := home_turn[i] + flying * home_growth[i]
	angle[i] = (angle[i] + clampi(diff / ease, -cap, cap)) & GameBoard.ANGLE_MASK
	return true

# The enemies that can be shot
func list_targets(enemies: EnemyManager) -> PackedInt32Array:
	var targets := PackedInt32Array()
	var n := enemies.is_used.find(1)
	while n != -1:
		if enemies.can_be_shot(n):
			targets.append(n)
		n = enemies.is_used.find(1, n + 1)
	return targets

# Shot i explodes (EXP): its damage to every target within its blast. Returns
# the damage dealt
func explode(i: int, enemies: EnemyManager, targets: PackedInt32Array) -> int:
	var dealt := 0
	for e in targets:
		var ddx := enemies.x_pos[e] - x_pos[i]
		var ddy := enemies.y_pos[e] - y_pos[i]
		var reach := enemies.radius[e] + blast[i]
		if ddx * ddx + ddy * ddy <= reach * reach:
			enemies.damage(e, damage[i])
			dealt += damage[i]
	(explosions if from_bomb[i] else bursts).append_array([x_pos[i], y_pos[i], blast[i]])
	is_used[i] = 0
	from_bomb[i] = 0
	return dealt

# The bomb is over: its exploding shots that reached nothing explode where they are
func explode_all(enemies: EnemyManager) -> void:
	var targets := list_targets(enemies)
	var i := from_bomb.find(1)
	while i != -1:
		if is_used[i] and blast[i] > 0:
			explode(i, enemies, targets)
		i = from_bomb.find(1, i + 1)

# Clears every shot
func clear() -> void:
	is_used.fill(0)
	from_bomb.fill(0)
