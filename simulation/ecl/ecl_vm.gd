extends EnemyControl
class_name EclVM

# ---------------------------------------------------------------------------
# The script machine: reading compiled scripts (ECLParser), variables,
# expressions, and running threads. run_thread() does the control flow
# itself (IS_CONTROL: JMP, CAL, REP, TGO, PAU...); every other
# instruction goes to run_action() (EclActions).
# ---------------------------------------------------------------------------


# Opcodes run_thread handles itself
static var IS_CONTROL: PackedByteArray = make_is_control()

# Builds IS_CONTROL
static func make_is_control() -> PackedByteArray:
	var table := PackedByteArray()
	table.resize(ECLInstructions.Opcodes.size())
	var O := ECLInstructions.Opcodes
	for op in [O.JMP, O.CAL, O.CAK, O.RET, O.REP, O.END, O.TGO, O.TEN, O.TKA, O.TKI, O.PAU]:
		table[op] = 1
	return table

# The instructions that don't look at the bullets: the volleys go on waiting
# (WaitingVolleys). Before any other one, they're fired
static var KEEPS_WAITING: PackedByteArray = make_keeps_waiting()

static func make_keeps_waiting() -> PackedByteArray:
	var table := PackedByteArray()
	table.resize(ECLInstructions.Opcodes.size())
	var O := ECLInstructions.Opcodes
	for op in SetupBlock.WRITES.keys() + [O.BRS, O.BVL, O.BTR, O.SPA, O.SPR, O.SPF, O.SET, O.SFX]:
		table[op] = 1
	return table

const CALL_PARAMS := 4   # places for parameters in a CAL

# What the label of a CRV may do: it only computes
const ON_CURVE := [ECLInstructions.Opcodes.JMP, ECLInstructions.Opcodes.CAL, ECLInstructions.Opcodes.CAK, ECLInstructions.Opcodes.RET,
	ECLInstructions.Opcodes.REP, ECLInstructions.Opcodes.END, ECLInstructions.Opcodes.SET]

# ---------------------------------------------------------------------------
# Variables
# ---------------------------------------------------------------------------

@warning_ignore("integer_division")
# Reads a variable
func get_var(enemy: int, slot: int) -> int:
	# Plain variables first: the built-ins below are a long match
	if slot < VAR_COUNT:
		if slot < SHARED_VARS:
			return variables[enemy * SHARED_VARS + slot]
		return t_vars[cur * LOCAL_VARS + slot - SHARED_VARS]
	match slot:
		VAR_X:
			return origin_x(enemy)
		VAR_Y:
			return origin_y(enemy)
		VAR_PX:
			return player.x_pos
		VAR_PY:
			return player.y_pos
		VAR_T:
			return age[enemy]
		VAR_SLAVE:
			return int(parent[enemy] != -1)
		VAR_PARX:
			return x_pos[parent[enemy]] if has_parent(enemy) else x_pos[enemy]
		VAR_PARY:
			return y_pos[parent[enemy]] if has_parent(enemy) else y_pos[enemy]
		VAR_PHP:
			return hp[parent[enemy]] if has_parent(enemy) else hp[enemy]
		VAR_AIM:
			return Math.iatan2(player.x_pos - origin_x(enemy), player.y_pos - origin_y(enemy))
		VAR_FW:
			return GameBoard.FIELD_WIDTH
		VAR_FH:
			return GameBoard.FIELD_HEIGHT
		VAR_CX:
			return GameBoard.FIELD_WIDTH / 2
		VAR_CY:
			return GameBoard.FIELD_HEIGHT / 2
		VAR_HP:
			return hp[enemy]
		VAR_LVL:
			return level
		VAR_DIST:
			var to_x := player.x_pos - origin_x(enemy)
			var to_y := player.y_pos - origin_y(enemy)
			return Math.isqrt(to_x * to_x + to_y * to_y)
		VAR_RANG:
			return next_random() & GameBoard.ANGLE_MASK
		VAR_TIME:
			return spell_timer[card_slot[enemy]]
		VAR_ENEMIES:
			var count := 0
			var other := is_used.find(1)
			while other != -1:
				if other != enemy and is_stage[other] == 0 and role[other] == Role.ENEMY:
					count += 1
				other = is_used.find(1, other + 1)
			return count
		VAR_BOSS:
			var boss := is_boss.find(1)
			while boss != -1:
				if is_used[boss] and is_stage[boss] == 0:
					return 1
				boss = is_boss.find(1, boss + 1)
			return 0
		VAR_SELFX:
			return x_pos[enemy]
		VAR_SELFY:
			return y_pos[enemy]
		VAR_BOSSX, VAR_BOSSY, VAR_BOSSHP:
			var boss := find_boss(enemy)
			if boss == -1:
				ScriptReport.error("$BOSSX / $BOSSY / $BOSSHP read with no boss there (check $BOSS first): the result is 0", "there's no boss: its place and its HP are 0 (check This.boss.is_alive first)")
				return 0
			if slot == VAR_BOSSHP:
				return hp[boss]
			return x_pos[boss] if slot == VAR_BOSSX else y_pos[boss]
		VAR_MOVING:
			return int(is_moving(enemy))
		VAR_NEW:
			return last_spawned
		VAR_LASER:
			return last_laser
		VAR_PLANE:
			return scenery.planes.last_number if scenery != null else 0
		VAR_DECORATION:
			return scenery.objects.last_number if scenery != null else 0
		VAR_WEATHER:
			return scenery.weather.last_number if scenery != null else 0
		VAR_RESULT:
			return t_result[cur]
		VAR_RESULT2:
			return t_result2[cur]
		VAR_MAX_HP:
			return hp_max[enemy]
		VAR_TASK:
			return last_task
		VAR_LIVES:
			return player.lives
		VAR_BOMBS:
			return player.bombs
		VAR_POWER:
			return player.power
		VAR_GRAZE:
			return player.graze
		VAR_FOCUS:
			return int(player.is_focus)
		VAR_BOMBING:
			return int(player.bomb_timer > 0)
		VAR_TEAM:
			return count_team()
		VAR_IN_TEAM:
			return in_team[enemy]
		VAR_SHARED:
			return int(find_enemy(team_host) != -1)
		VAR_WAITING:
			return is_waiting[enemy]
		VAR_STAGE:
			return enemy_number(stage_enemy) if stage_enemy != -1 and is_used[stage_enemy] == 1 and generation[stage_enemy] == stage_gen else 0
		VAR_SKIPPING:
			return int(skip_to != "")
		VAR_CAMX:
			return terrain.camera_x
		VAR_CAMY:
			return terrain.camera_y
		VAR_MAPW:
			return terrain.width()
		VAR_MAPH:
			return terrain.height()
		VAR_INX:
			return player.input_x()
		VAR_INY:
			return player.input_y()
		VAR_PSPEED:
			return player.speed_now()
		VAR_GROUND:
			return int(terrain.is_on_ground(player, self))
		VAR_ANSWER:
			return dialogue.answer
		VAR_SCORE:
			return player.score
		VAR_SAYING:
			return int(dialogue.is_waiting(task_number(cur)))
	if slot < SHARED_VARS:
		return variables[enemy * SHARED_VARS + slot]
	return t_vars[cur * LOCAL_VARS + slot - SHARED_VARS]

# The boss an enemy is with, or else the first one of the fight, -1 if there's none
func find_boss(enemy: int) -> int:
	var boss := boss_with(card_slot[enemy])
	var card := 0
	while boss == -1 and card < MAX_CARDS:
		boss = boss_with(card)
		card += 1
	return boss

# The boss whose card is number `card`, -1 if it's not there
func boss_with(card: int) -> int:
	var i := is_boss.find(1)
	while i != -1:
		if is_used[i] and card_slot[i] == card and is_stage[i] == 0:
			return i
		i = is_boss.find(1, i + 1)
	return -1

# Writes a variable
func set_var(enemy: int, slot: int, value: int) -> void:
	if slot < SHARED_VARS:
		variables[enemy * SHARED_VARS + slot] = value
	else:
		t_vars[cur * LOCAL_VARS + slot - SHARED_VARS] = value

# ---------------------------------------------------------------------------
# Reading the script (always through the current thread's pointer)
# ---------------------------------------------------------------------------

# Code of the running thread (NOT in the game state)
var cur_code := PackedInt32Array()

# Value at the thread's pointer
func get_ecl_value(_enemy: int) -> int:
	return cur_code[t_pointer[cur]]

# Next value, as is
func next_value(_enemy: int) -> int:
	t_pointer[cur] += 1
	return cur_code[t_pointer[cur]]

# Next argument (value, variable or expression)
func arg(enemy: int, kinds: int, index: int) -> int:
	t_pointer[cur] += 1
	var raw := cur_code[t_pointer[cur]]
	match (kinds >> (2 * index)) & 3:
		ECLExpr.ARG_VAR:
			return get_var(enemy, raw)
		ECLExpr.ARG_EXPR:
			return eval_expr(enemy, raw)
	return raw

# ---------------------------------------------------------------------------
# Expressions
# ---------------------------------------------------------------------------

# Evaluates a compiled expression (see ECLExpr.Expr) with a small stack
@warning_ignore("integer_division")
# Computes an expression
func eval_expr(enemy: int, offset: int) -> int:
	var code := ECLScripts.exprs
	var end := offset + 1 + code[offset]
	var i := offset + 1
	var sp := 0
	while i < end:
		var op := code[i]
		match op:
			ECLExpr.Expr.E_CONST:
				expr_stack[sp] = code[i + 1]
				sp += 1
				i += 2
				continue
			ECLExpr.Expr.E_VAR:
				expr_stack[sp] = get_var(enemy, code[i + 1])
				sp += 1
				i += 2
				continue
			ECLExpr.Expr.E_ITEM:
				expr_stack[sp - 1] = code[i + 2 + posmod(expr_stack[sp - 1], code[i + 1])]
				i += 2 + code[i + 1]
				continue
			ECLExpr.Expr.E_NEG:
				expr_stack[sp - 1] = -expr_stack[sp - 1]
			ECLExpr.Expr.E_NOT:
				expr_stack[sp - 1] = int(expr_stack[sp - 1] == 0)
			ECLExpr.Expr.E_FN:
				sp = call_function(enemy, code[i + 1], sp)
				i += 2
				continue
			# The common binary operators inline (a call to apply_binary costs
			# more than the operation)
			ECLExpr.Expr.E_ADD:
				sp -= 1
				expr_stack[sp - 1] += expr_stack[sp]
			ECLExpr.Expr.E_SUB:
				sp -= 1
				expr_stack[sp - 1] -= expr_stack[sp]
			ECLExpr.Expr.E_MUL:
				sp -= 1
				expr_stack[sp - 1] *= expr_stack[sp]
			_:
				sp -= 1
				if (op == ECLExpr.Expr.E_DIV or op == ECLExpr.Expr.E_MOD) and expr_stack[sp] == 0:
					ScriptReport.error("division by zero: the result is 0")
				expr_stack[sp - 1] = ECLExpr.apply_binary(op, expr_stack[sp - 1], expr_stack[sp])
		i += 1
	return expr_stack[0]

# Runs function number fn on the top of the stack, returns the new stack size
@warning_ignore("integer_division")
# Runs an expression function
func call_function(enemy: int, fn: int, sp: int) -> int:
	if fn >= ECLExpr.FN_ENEMY:
		return call_enemy_function(enemy, fn, sp)
	match fn:
		0:  # abs(v)
			expr_stack[sp - 1] = absi(expr_stack[sp - 1])
			return sp
		1:  # min(a, b)
			expr_stack[sp - 2] = mini(expr_stack[sp - 2], expr_stack[sp - 1])
		2:  # max(a, b)
			expr_stack[sp - 2] = maxi(expr_stack[sp - 2], expr_stack[sp - 1])
		3:  # clamp(v, low, high)
			expr_stack[sp - 3] = clampi(expr_stack[sp - 3], expr_stack[sp - 2], expr_stack[sp - 1])
			return sp - 2
		4:  # rand(low, high), both included
			expr_stack[sp - 2] = random_range(expr_stack[sp - 2], expr_stack[sp - 1])
		5:  # sin(angle, length)
			expr_stack[sp - 2] = Math.isin(expr_stack[sp - 2]) * expr_stack[sp - 1] / GameBoard.TRIG_SCALE
		6:  # cos(angle, length)
			expr_stack[sp - 2] = Math.icos(expr_stack[sp - 2]) * expr_stack[sp - 1] / GameBoard.TRIG_SCALE
		7:  # angle(dx, dy)
			expr_stack[sp - 2] = Math.iatan2(expr_stack[sp - 2], expr_stack[sp - 1])
		8:  # dist(dx, dy)
			var ddx := expr_stack[sp - 2]
			var ddy := expr_stack[sp - 1]
			expr_stack[sp - 2] = Math.isqrt(ddx * ddx + ddy * ddy)
		9:  # px(n)
			expr_stack[sp - 1] *= GameBoard.UNIT
			return sp
		10:  # deg(n)
			expr_stack[sp - 1] = expr_stack[sp - 1] * GameBoard.ANGLE_UNIT / 360
			return sp
		11:  # pick(condition, a, b): a if the condition isn't 0, else b
			expr_stack[sp - 3] = expr_stack[sp - 2] if expr_stack[sp - 3] != 0 else expr_stack[sp - 1]
			return sp - 2
	return sp - 1

# Runs a function about another enemy (enemy_x...). Gone: at this enemy's
# place, with nothing else
func call_enemy_function(enemy: int, fn: int, sp: int) -> int:
	if fn == 19:  # task_running(task), one of this enemy's
		expr_stack[sp - 1] = int(find_task(enemy, expr_stack[sp - 1]) != -1)
		return sp
	if fn >= 27:
		return call_more_function(enemy, fn, sp)
	if fn >= 20:
		expr_stack[sp - 1] = laser_value(enemy, fn, expr_stack[sp - 1])
		return sp
	if fn == 18:  # enemy_var(e, n)
		sp -= 1
	var other := find_enemy(expr_stack[sp - 1])
	var value := 0
	match fn:
		12:
			value = x_pos[enemy if other == -1 else other]
		13:
			value = y_pos[enemy if other == -1 else other]
		_:
			if other != -1:
				match fn:
					14: value = maxi(hp[other], 0)
					15: value = int(dying[other] == 0)
					16: value = int(is_moving(other))
					17: value = age[other]
					18: value = variables[other * SHARED_VARS + clampi(expr_stack[sp], 0, SHARED_VARS - 1)]
	expr_stack[sp - 1] = value
	return sp

# An entity by its number, or SELF_NUMBER, or PLAYER_NUMBER (while a script
# moves it). -1 if it isn't there
func find_entity(enemy: int, number: int) -> int:
	match number:
		SELF_NUMBER:
			return enemy
		PLAYER_NUMBER:
			return PLAYER_SLOT if player_leader != -1 else -1
	return find_enemy(number)

# How an entity moves. On a path: how it moved in the last frame. Gravity isn't counted
func movement_value(who: int, fn: int) -> int:
	var is_free := move_mode[who] == Move.VELOCITY
	match fn:
		46:
			return angle[who] if is_free or (dx[who] == 0 and dy[who] == 0) else Math.iatan2(dx[who], dy[who])
		47:
			return speed[who] if is_free else Math.isqrt(dx[who] * dx[who] + dy[who] * dy[who])
		48:
			return int(terrain.holds_entity(self, who))
	return int(is_moving(who))

# More math, and the lists
@warning_ignore("integer_division")
func call_more_function(enemy: int, fn: int, sp: int) -> int:
	match fn:
		27:  # sqrt(v)
			expr_stack[sp - 1] = Math.isqrt(maxi(expr_stack[sp - 1], 0))
			return sp
		28:  # ease(amount, easing): amount and result from 0 to 256
			var whole := BulletManager.NORMAL_SCALE
			expr_stack[sp - 2] = Math.easing(clampi(expr_stack[sp - 2], 0, whole), whole, expr_stack[sp - 1]) * whole / GameBoard.TRIG_SCALE
		29:  # lerp(from, to, amount)
			expr_stack[sp - 3] += (expr_stack[sp - 2] - expr_stack[sp - 3]) * expr_stack[sp - 1] / BulletManager.NORMAL_SCALE
			return sp - 2
		30:  # list_get(list, n): past the end, from the start again; 0 if it's empty
			var list := read_list(enemy, expr_stack[sp - 2])
			expr_stack[sp - 2] = 0 if list.is_empty() else list[posmod(expr_stack[sp - 1], list.size())]
		31:  # list_size(list)
			expr_stack[sp - 1] = read_list(enemy, expr_stack[sp - 1]).size()
			return sp
		32:  # list_alive(list, holds): without the ones that are gone
			prune_list(enemy, expr_stack[sp - 2], expr_stack[sp - 1])
			expr_stack[sp - 2] = read_list(enemy, expr_stack[sp - 2]).size()
		33:  # got_message(n) 1 during the frame after MSG n
			var message := expr_stack[sp - 1]
			expr_stack[sp - 1] = int(message in messages or skip_to != "")
			return sp
		34:  # nearest_enemy(kinds, x, y) the number of the nearest other enemy of one of these kinds (EKI; 0 = any), 0 if none
			var wanted := expr_stack[sp - 3]
			var near_x := expr_stack[sp - 2]
			var near_y := expr_stack[sp - 1]
			expr_stack[sp - 3] = nearest_enemy(enemy, wanted, near_x, near_y)
			return sp - 2
		35:  # next_enemy(kinds, e) to go over them: the first one for e = 0, then the one after e; 0 at the end
			var wanted := expr_stack[sp - 2]
			var after := expr_stack[sp - 1]
			expr_stack[sp - 2] = next_enemy(wanted, after)
		36:  # count_enemies(kinds) how many there are
			var wanted := expr_stack[sp - 1]
			expr_stack[sp - 1] = count_enemies(wanted)
			return sp
		37:  # count_bullets(x, y, radius) how many bullets are there
			var near_x := expr_stack[sp - 3]
			var near_y := expr_stack[sp - 2]
			var near_radius := expr_stack[sp - 1]
			expr_stack[sp - 3] = bullet_manager.count_in_circle(near_x, near_y, near_radius)
			return sp - 2
		51:  # clear_group(group, frames) XCL, and how many bullets it removed
			bullet_manager.fire_waiting()
			var cleared := expr_stack[sp - 2]
			expr_stack[sp - 2] = bullet_manager.group_cancel(cleared, maxi(expr_stack[sp - 1], 0))
			lasers.group_clear(cleared)
			return sp - 1
		52:  # clear_circle(group, frames, x, y, radius) the same in a circle, without the lasers
			expr_stack[sp - 5] = bullet_manager.cancel_in_area(expr_stack[sp - 5], maxi(expr_stack[sp - 4], 0), expr_stack[sp - 3], expr_stack[sp - 2], maxi(expr_stack[sp - 1], 0), -1, 0)
			return sp - 4
		53:  # clear_box(group, frames, x, y, width, height, angle) the same in a box turned around its middle
			expr_stack[sp - 7] = bullet_manager.cancel_in_area(expr_stack[sp - 7], maxi(expr_stack[sp - 6], 0), expr_stack[sp - 5], expr_stack[sp - 4],
					maxi(expr_stack[sp - 3], 0), maxi(expr_stack[sp - 2], 0), expr_stack[sp - 1])
			return sp - 6
		38:  # beat_time(beats) how long some beats last, in frames; beats in 256ths (256 = one)
			var beats := expr_stack[sp - 1]
			expr_stack[sp - 1] = beats * 3600 / (256 * bpm)
			return sp
		39:  # to_beat(beats) frames until the next beat (256), half beat (128), group of 4 (1024)...; 1 or more
			var beats := expr_stack[sp - 1]
			var step := maxi(beats, 1) * 3600            # in 256 * bpm ths of a frame
			var now := (music_time - first_beat) * 256 * bpm
			var next := (Math.floor_div(now, step) + 1) * step
			expr_stack[sp - 1] = maxi(-Math.floor_div(-next, 256 * bpm) + first_beat - music_time, 1)
			return sp
		40:  # is_pressed(key) 1 on the frame the player presses it: 16 shoot, 32 focus, 64 charge, 128 bomb, 1 2 4 8 up down left right
			var key := expr_stack[sp - 1]
			expr_stack[sp - 1] = int(player.pressed(key) or (game_speed != null and game_speed.pressed & key != 0))
			return sp
		41:  # is_held(key) 1 while the player holds it
			var key := expr_stack[sp - 1]
			expr_stack[sp - 1] = int(player.held(key))
			return sp
		42:  # rule(n) a rule of the player (PRL)
			var n := expr_stack[sp - 1]
			expr_stack[sp - 1] = player.rule[clampi(n, 0, player.rule.size() - 1)]
			return sp
		43:  # kept(name, value) a value kept by KEP, or value if it never was
			var key := expr_stack[sp - 2]
			var without := expr_stack[sp - 1]
			expr_stack[sp - 2] = kept.get(key, without)
		44:  # other_bullet(n) in a BTC event, the bullet touched: 0 x, 1 y, 2 angle, 3 speed, 4 color, 5-8 its values (BVL)
			var what := expr_stack[sp - 1]
			expr_stack[sp - 1] = other_value(what)
			return sp
		45:  # enemy_class(e) its class (ECN), 0 if it's gone
			var other := find_enemy(expr_stack[sp - 1])
			expr_stack[sp - 1] = 0 if other == -1 else class_number[other]
			return sp
		46, 47, 48, 49:  # entity_angle(e) entity_speed(e) on_ground(e) is_moving(e)
			var who := find_entity(enemy, expr_stack[sp - 1])
			expr_stack[sp - 1] = 0 if who == -1 else movement_value(who, fn)
			return sp
		50:  # team_boss(n, is_own) boss number n of this one's team (its card's number), 0 if it's gone
			expr_stack[sp - 2] = team_boss(enemy, expr_stack[sp - 2], expr_stack[sp - 1] != 0)
	return sp - 1

# Test for an enemy of one of these kinds (EKI; 0: any), still alive
func is_kind(enemy: int, wanted: int) -> bool:
	return is_stage[enemy] == 0 and dying[enemy] == 0 and (wanted == 0 and role[enemy] == Role.ENEMY or kinds[enemy] & wanted != 0)

# The number of the nearest one to a place, 0 if there's none. Not the one who asks
func nearest_enemy(enemy: int, wanted: int, near_x: int, near_y: int) -> int:
	var best := -1
	var best_distance := 0
	var i := is_used.find(1)
	while i != -1:
		if i != enemy and is_kind(i, wanted):
			var to_x := x_pos[i] - near_x
			var to_y := y_pos[i] - near_y
			var distance := to_x * to_x + to_y * to_y
			if best == -1 or distance < best_distance:
				best = i
				best_distance = distance
		i = is_used.find(1, i + 1)
	return enemy_number(best)

# The number of the one that comes after another (0: the first), 0 at the end
func next_enemy(wanted: int, after: int) -> int:
	var i := is_used.find(1, 0 if after <= 0 else after % GameBoard.MAX_ENEMIES + 1)
	while i != -1:
		if is_kind(i, wanted):
			return enemy_number(i)
		i = is_used.find(1, i + 1)
	return 0

# How many there are
func count_enemies(wanted: int) -> int:
	var count := 0
	var i := is_used.find(1)
	while i != -1:
		count += int(is_kind(i, wanted))
		i = is_used.find(1, i + 1)
	return count

# What laser_x()... give
func laser_value(enemy: int, fn: int, number: int) -> int:
	var l := lasers.find_laser(number)
	match fn:
		20: return x_pos[enemy] if l == -1 else lasers.x_pos[l]
		21: return y_pos[enemy] if l == -1 else lasers.y_pos[l]
		22: return 0 if l == -1 else lasers.angle[l]
		23: return x_pos[enemy] if l == -1 else lasers.tip(l).x
		24: return y_pos[enemy] if l == -1 else lasers.tip(l).y
		25: return int(l != -1)
	return int(l != -1 and lasers.is_harmful(l))

# ---------------------------------------------------------------------------
# Running threads
# ---------------------------------------------------------------------------

# Runs an enemy's threads for one frame
func step_scripts(enemy: int) -> void:
	if scripts[enemy] == -1:
		return
	ScriptReport.vm = self
	for t in MAX_THREADS:
		cur = enemy * MAX_THREADS + t
		if t_active[cur] == 0:
			continue
		if t_counter[cur] > 0:   # waiting (PAU): no call (run_thread checks it too)
			t_counter[cur] -= 1
			continue
		run_thread(enemy)
		if is_used[enemy] == 0:
			break
	ScriptReport.vm = null

# Runs a BRS and the instructions after it that only describe the bullet, all at
# once (see SetupBlock). Returns how many there were, the pointer is on the last one
func run_setup_block(enemy: int) -> int:
	var key := scripts[enemy] * ECLScripts.SCRIPT_SHIFT + t_pointer[cur]
	var block: SetupBlock = ECLScripts.setups.get(key)
	var row := cur * CFG
	if block == null:
		# The first time: one by one, to see what they write
		block = SetupBlock.find(cur_code, t_pointer[cur])
		while true:
			var word := cur_code[t_pointer[cur]]
			run_action(enemy, word & 0xFF, word >> 8)
			if t_pointer[cur] >= block.last:
				break
			t_pointer[cur] += 1
		block.read_values(bullet_cfg, row)
		ECLScripts.setups[key] = block
		return block.count
	# (steps past the last one stay 0)
	if bullet_manager.use_core and BulletManager.CORE_VERSION >= BulletManager.CORE_TOUCHES:
		ClassDB.class_call_static(&"BulletCore", &"write_setup", self, row, block.keys, block.values, block.steps_end, used_cfg_end(row))
	else:
		var old_end := used_cfg_end(row)
		for k in block.keys.size():
			bullet_cfg[row + block.keys[k]] = block.values[k]
		for k in range(block.steps_end, old_end):
			bullet_cfg[row + k] = 0
	if not block.live.is_empty():
		for k in block.live.size():
			var word := cur_code[block.live[k]]
			t_pointer[cur] = block.live[k]
			bullet_cfg[row + BulletManager.CFG_STEP_COUNT] = block.live_steps[k]   # where a BSQ writes
			run_action(enemy, word & 0xFF, word >> 8)
		bullet_cfg[row + BulletManager.CFG_STEP_COUNT] = block.step_count
	t_pointer[cur] = block.last
	return block.count

@warning_ignore("integer_division")
# Runs a thread until it waits or ends (ScriptReport.vm is set around it)
func run_thread(enemy: int) -> void:
	if t_counter[cur] > 0:
		t_counter[cur] -= 1
		return
	var code_array: PackedInt32Array = ECLScripts.scripts[scripts[enemy]]
	cur_code = code_array
	var locals := ECLScripts.script_locals[scripts[enemy]]   # the variables this file uses: a call saves only these
	var is_curve := cur == CURVE_THREAD
	var executed := 0
	var loop_at := -1         # once it has run for long: the first instruction it goes back to...
	var loop_depth := CALL_DEPTH + 1   # ...outside the methods called in the loop
	while true:
		if t_pointer[cur] >= code_array.size():
			t_active[cur] = 0
			return
		executed += 1
		if executed > LOOP_WATCHED_FROM:
			if t_call_depth[cur] < loop_depth or (t_call_depth[cur] == loop_depth and t_pointer[cur] < loop_at):
				loop_depth = t_call_depth[cur]
				loop_at = t_pointer[cur]
			if executed > MAX_INSTRUCTIONS_PER_TICK:
				report_endless_loop(loop_at)
				t_active[cur] = 0
				return

		var word: int = code_array[t_pointer[cur]]
		# Opcode in 8 bits, then 2 bits per argument kind
		var opcode := word & 0xFF
		var mask := word >> 8

		if is_curve and not opcode in ON_CURVE:
			ScriptReport.error("a curve only computes: %s can't be in the label of a CRV" % ECLInstructions.Opcodes.keys()[opcode])
			t_active[cur] = 0
			return

		if opcode == ECLInstructions.Opcodes.BRS:
			executed += run_setup_block(enemy) - 1
			t_pointer[cur] += 1
			continue

		# Most instructions aren't control flow: straight to run_action
		if opcode >= IS_CONTROL.size() or IS_CONTROL[opcode] == 0:
			if bullet_manager.waiting.count > 0 and (opcode >= KEEPS_WAITING.size() or KEEPS_WAITING[opcode] == 0):
				bullet_manager.fire_waiting()
			if not run_action(enemy, opcode, mask):
				return
			t_pointer[cur] += 1
			continue

		match opcode:
			# ---------------- J: jumps, subroutines, loops ----------------
			ECLInstructions.Opcodes.JMP:
				var address := next_value(enemy)
				if arg(enemy, mask, 1) != 0:
					t_pointer[cur] = address
					continue

			ECLInstructions.Opcodes.CAL, ECLInstructions.Opcodes.CAK:
				# CAK: the first `kept` variables are shared with the caller
				var first := int(opcode == ECLInstructions.Opcodes.CAK)
				var kept := arg(enemy, mask, 0) if first == 1 else 0
				var address := next_value(enemy)
				# Four places for the parameters, then how many were given
				var given := cur_code[t_pointer[cur] + CALL_PARAMS + 1]
				var params := []
				for p in given:
					params.append(arg(enemy, mask, first + 1 + p))
				t_pointer[cur] += CALL_PARAMS - given + 1
				var depth := t_call_depth[cur]
				if depth >= CALL_DEPTH:
					ScriptReport.error("CAL more than %d deep (recursion without RET?), stopped" % CALL_DEPTH, "methods calling each other more than %d deep: it stops here (does one call itself?)" % CALL_DEPTH)
					t_active[cur] = 0
					return
				# Save the return address, the caller's locals and its loops
				var frame := cur * CALL_DEPTH + depth
				t_call_stack[frame] = t_pointer[cur] + 1
				t_call_loop[frame] = t_loop_base[cur]
				t_call_kept[frame] = kept
				for v in locals:
					t_call_locals[frame * LOCAL_VARS + v] = t_vars[cur * LOCAL_VARS + v]
				# Parameters overwrite $32, $33... (the others keep the caller's values)
				for p in given:
					t_vars[cur * LOCAL_VARS + kept + p] = params[p]
				t_loop_base[cur] = t_loop_depth[cur]
				t_call_depth[cur] = depth + 1
				t_pointer[cur] = address
				continue

			ECLInstructions.Opcodes.RET:
				var depth := t_call_depth[cur]
				if depth == 0:
					ScriptReport.error("RET without CAL")
					t_active[cur] = 0
					return
				var result := arg(enemy, mask, 0)
				t_result2[cur] = arg(enemy, mask, 1)
				t_result[cur] = result
				# Restore the caller's locals and loops, drop the subroutine's loops
				var frame := cur * CALL_DEPTH + depth - 1
				for v in range(t_call_kept[frame], locals):
					t_vars[cur * LOCAL_VARS + v] = t_call_locals[frame * LOCAL_VARS + v]
				t_loop_depth[cur] = t_loop_base[cur]
				t_loop_base[cur] = t_call_loop[frame]
				t_call_depth[cur] = depth - 1
				t_pointer[cur] = t_call_stack[frame]
				continue

			ECLInstructions.Opcodes.REP:
				var count := arg(enemy, mask, 0)
				var end_address := next_value(enemy)
				var forever := next_value(enemy)
				var body := t_pointer[cur] + 1
				if forever == 0 and count <= 0:
					t_pointer[cur] = end_address
					continue
				# Reuses a loop left with a jump
				var depth := t_loop_depth[cur]
				for d in range(t_loop_base[cur], depth):
					if t_loop_start[cur * LOOP_DEPTH + d] == body:
						depth = d
						break
				if depth >= LOOP_DEPTH:
					ScriptReport.error("REP more than %d deep, stopped" % LOOP_DEPTH, "loops more than %d deep in each other: it stops here" % LOOP_DEPTH)
					t_active[cur] = 0
					return
				t_loop_start[cur * LOOP_DEPTH + depth] = body
				t_loop_left[cur * LOOP_DEPTH + depth] = 0 if forever else count
				t_loop_depth[cur] = depth + 1
				t_pointer[cur] = body
				continue

			ECLInstructions.Opcodes.END:
				var depth := t_loop_depth[cur]
				if depth <= t_loop_base[cur]:
					ScriptReport.error("END reached outside its REP (jumped into a loop?)")
					t_active[cur] = 0
					return
				var index := cur * LOOP_DEPTH + depth - 1
				var left := t_loop_left[index]
				if left == 0:
					t_pointer[cur] = t_loop_start[index]
					continue
				left -= 1
				if left > 0:
					t_loop_left[index] = left
					t_pointer[cur] = t_loop_start[index]
					continue
				t_loop_depth[cur] = depth - 1

			# ---------------- T: threads ----------------
			ECLInstructions.Opcodes.TGO:
				var address := next_value(enemy)
				var params: Array[int] = []
				for p in THREAD_PARAMS:
					params.append(arg(enemy, mask, 1 + p))
				var thread := start_thread(enemy, address, cur)
				last_task = task_number(thread)
				if thread != -1:
					for p in THREAD_PARAMS:
						t_vars[thread * LOCAL_VARS + p] = params[p]
					t_has_origin[thread] = t_has_origin[cur]
					t_origin_x[thread] = t_origin_x[cur]
					t_origin_y[thread] = t_origin_y[cur]
					t_src_bullet[thread] = t_src_bullet[cur]
					t_src_gen[thread] = t_src_gen[cur]

			ECLInstructions.Opcodes.TEN:
				t_active[cur] = 0
				return

			ECLInstructions.Opcodes.TKA:
				for t in MAX_THREADS:
					var index := enemy * MAX_THREADS + t
					if index != cur:
						t_active[index] = 0

			ECLInstructions.Opcodes.TKI:
				var task := find_task(enemy, arg(enemy, mask, 0))
				if task != -1:
					t_active[task] = 0
				if task == cur:
					return

			# ---------------- Waiting ----------------
			ECLInstructions.Opcodes.PAU:
				var frames := arg(enemy, mask, 0)
				t_pointer[cur] += 1
				if frames > 0:
					t_counter[cur] = frames - 1
					return
				continue

			# ---------------- Everything else: see EclActions ----------------
			_:
				if not run_action(enemy, opcode, mask):
					return

		# Every instruction that didn't jump or stop ends here: move to the next one
		t_pointer[cur] += 1

# (OVERRIDDEN) See EclActions
func run_action(_enemy: int, _opcode: int, _mask: int) -> bool:
	return false

# A thread that never waits was stopped. at: the first instruction of the loop
func report_endless_loop(at: int) -> void:
	for d in range(t_loop_base[cur], t_loop_depth[cur]):
		if t_loop_start[cur * LOOP_DEPTH + d] == at:
			at -= 1   # its REP is the instruction before
			break
	ScriptReport.error_at(ScriptReport.running_script(), at, "more than %d instructions in one frame (a loop without PAU?), stopped" % MAX_INSTRUCTIONS_PER_TICK,
			"this loop never waits: put a wait(...) in it")

# ---------------------------------------------------------------------------
# Points of a CRV curve
# ---------------------------------------------------------------------------

# The points of a curve at some values of t: [x, y, x, y...]. Its label runs
# on CURVE_THREAD, as if it was called. Nothing of it stays in the game state
func shape_points(enemy: int, shape: PackedInt32Array, times: PackedInt32Array) -> PackedInt32Array:
	var points := PackedInt32Array()
	var caller := cur
	var caller_code := cur_code
	var caller_script := scripts[enemy]
	cur = CURVE_THREAD
	scripts[enemy] = shape[Shape.SCRIPT]
	ScriptReport.curve_script = shape[Shape.SCRIPT]
	var row := cur * LOCAL_VARS
	var frame := cur * CALL_DEPTH
	for t in times:
		t_vars[row] = t
		for p in 4:
			t_vars[row + 1 + p] = shape[Shape.P0 + p]
		t_active[cur] = 1
		t_pointer[cur] = shape[Shape.ADDRESS]
		t_call_depth[cur] = 1
		t_call_stack[frame] = ECLScripts.scripts[shape[Shape.SCRIPT]].size()   # RET leads to the end
		run_thread(enemy)
		points.append(t_result[cur])
		points.append(t_result2[cur])
	clear_curve_thread(maxi(ECLScripts.script_locals[scripts[enemy]], 5))
	cur = caller
	cur_code = caller_code
	scripts[enemy] = caller_script
	return points

# Empties CURVE_THREAD: what it last computed isn't part of the game.
# locals: how many variables it may have used
func clear_curve_thread(locals: int) -> void:
	var frame := CURVE_THREAD * CALL_DEPTH
	t_call_stack[frame] = 0
	for f in range(frame + 1, frame + CALL_DEPTH):   # the methods it called
		if t_call_stack[f] == 0:
			break
		t_call_stack[f] = 0
		t_call_kept[f] = 0
		t_call_loop[f] = 0
		for v in locals:
			t_call_locals[f * LOCAL_VARS + v] = 0
	for v in locals:
		t_vars[CURVE_THREAD * LOCAL_VARS + v] = 0
	for k in LOOP_DEPTH:   # its repeat blocks
		if t_loop_start[CURVE_THREAD * LOOP_DEPTH + k] == 0:
			break
		t_loop_start[CURVE_THREAD * LOOP_DEPTH + k] = 0
		t_loop_left[CURVE_THREAD * LOOP_DEPTH + k] = 0
	t_active[CURVE_THREAD] = 0
	t_call_depth[CURVE_THREAD] = 0
	t_loop_depth[CURVE_THREAD] = 0
	t_loop_base[CURVE_THREAD] = 0
	t_pointer[CURVE_THREAD] = 0
	t_result[CURVE_THREAD] = 0
	t_result2[CURVE_THREAD] = 0
