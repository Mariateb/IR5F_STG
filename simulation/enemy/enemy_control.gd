extends EnemyMovement
class_name EnemyControl

# ---------------------------------------------------------------------------
# What happens to enemies, outside of their scripts' control flow: spawning
# and deleting, shooting, damage and death, stages, spell cards and
# screen effects, sound. The script instructions (EclActions) call these.
# ---------------------------------------------------------------------------


# ---------------------------------------------------------------------------
# Spawning and deleting
# ---------------------------------------------------------------------------

# Default item drops
const DROP_POWER := 1
const DROP_POINTS := 1
const BOSS_DROP_POWER := 6
const BOSS_DROP_POINTS := 10

const BOSS_LOOK := 2   # Look.FAIRY_BIG: a boss that isn't given a look

# Spawns one enemy
func spawn(p_pos: Vector2i, p_hp: int, p_angle: int, p_radius: int, p_speed: int, p_is_boss: bool = false) -> int:
	var slot := is_used.find(0)
	if slot == -1:
		return -1
	is_used[slot] = 1
	x_pos[slot] = p_pos.x
	y_pos[slot] = p_pos.y
	hp[slot] = p_hp
	radius[slot] = p_radius
	is_boss[slot] = int(p_is_boss)
	card_slot[slot] = 0
	in_team[slot] = 0
	is_sharing[slot] = 0
	is_waiting[slot] = 0
	age[slot] = 0
	hp_max[slot] = p_hp
	mortal[slot] = int(p_hp > 0)
	dying[slot] = 0
	death_label[slot] = -1
	clear_thresholds(slot)
	clear_player_code(slot)
	bar_cards[slot] = 0
	health_bar[slot] = ECLNames.HealthBars.BAR_TOP if p_is_boss else ECLNames.HealthBars.BAR_HIDDEN
	bar_style[slot] = ECLNames.BarStyles.BAR_COLORS
	sprite[slot] = BOSS_LOOK if p_is_boss else 0
	portrait[slot] = -1
	kinds[slot] = 0
	class_number[slot] = 0
	role[slot] = Role.ENEMY
	touch_label[slot] = -1
	is_touched[slot] = 0
	draw_label[slot] = -1
	shot_label[slot] = -1
	shot_damage[slot] = 0
	wall_width[slot] = 0
	wall_height[slot] = 0
	is_anchored[slot] = 0
	is_stage[slot] = 0
	entered[slot] = 0
	# Default drops (EIT changes them): a boss phase drops more
	drop_power[slot] = BOSS_DROP_POWER if p_is_boss else DROP_POWER
	drop_points[slot] = BOSS_DROP_POINTS if p_is_boss else DROP_POINTS
	drop_pieces[slot] = 0

	parent[slot] = -1
	parent_gen[slot] = 0
	generation[slot] += 1

	reset_movement(slot)
	set_velocity(slot, p_angle, p_speed)
	dx[slot] = 0
	dy[slot] = 0
	bound_x1[slot] = 0
	bound_y1[slot] = 0
	bound_x2[slot] = GameBoard.FIELD_WIDTH
	bound_y2[slot] = GameBoard.FIELD_HEIGHT

	scripts[slot] = -1
	stop_threads(slot)
	clear_shared_vars(slot)
	return slot

# Gives an enemy a script
func set_ecl_script(enemy: int, script_value: int, start: int = 0, source: int = -1) -> void:
	scripts[enemy] = script_value
	stop_threads(enemy)
	clear_shared_vars(enemy)
	start_thread(enemy, start, source)

# Deletes an enemy and its slaves
func delete_enemy(enemy: int) -> void:
	is_used[enemy] = 0
	if in_team[enemy]:
		team_state[card_slot[enemy]] = TeamState.OUT
	if is_boss[enemy] and spell_active[card_slot[enemy]] and is_sharing[enemy] == 0:   # (a shared card isn't theirs: step_host)
		end_spell(card_slot[enemy])
	is_sharing[enemy] = 0
	delete_slaves(enemy)

# Deletes an enemy's slaves
func delete_slaves(enemy: int) -> void:
	for i in GameBoard.MAX_ENEMIES:
		if is_used[i] and parent[i] == enemy and parent_gen[i] == generation[enemy]:
			delete_enemy(i)

# Ends a spell card
func end_spell(card: int) -> void:
	spell_active[card] = 0
	spell_name[card] = ""
	spell_type[card] = ECLNames.CardTypes.REGULAR
	spell_frames[card] = 0
	spell_timer[card] = 0
	spell_delay[card] = 0
	clear_alarms(card)

# Dissolve Spell: a Last Word ends as if its boss had been shot down
func dissolve_spell() -> void:
	for card in MAX_CARDS:
		if spell_type[card] != ECLNames.CardTypes.LAST_WORD:
			continue
		end_spell(card)
		for i in GameBoard.MAX_ENEMIES:
			if is_used[i] and is_boss[i] and not is_stage[i] and dying[i] == 0 and card_slot[i] == card:
				end_attack(i)

# Ends a boss's attack: its HP falls to the end of it (the next threshold, or
# 0), so what comes after runs (EDT / ETH, Card.on_end)
func end_attack(enemy: int) -> void:
	enemy = bar_owner(enemy)
	mortal[enemy] = 1   # also a boss that was never given HP
	hp[enemy] = mini(hp[enemy], next_attack_hp(enemy))

# Nobody else can come in
func report_no_room() -> void:
	ScriptReport.error("no free enemy slot (%d at most)" % GameBoard.MAX_ENEMIES, "there are already %d enemies: this one doesn't come in" % GameBoard.MAX_ENEMIES)

# Spawns an enemy running another script (ESP / EBS)
func spawn_scripted(packed: int, pos: Vector2i, p_hp: int, params: Array[int], boss: bool) -> int:
	@warning_ignore("integer_division")
	var script_id := packed / ECLScripts.SCRIPT_SHIFT
	var start := packed % ECLScripts.SCRIPT_SHIFT
	var e := spawn(pos, p_hp, 0, CHILD_RADIUS, 0, boss)
	if e == -1:
		report_no_room()
		return -1
	set_ecl_script(e, script_id, start)
	for p in mini(params.size(), CHILD_PARAMS):
		variables[e * SHARED_VARS + p] = params[p]
	return e

# ---------------------------------------------------------------------------
# Damage and death
# ---------------------------------------------------------------------------

# Test for an enemy that can be shot
func is_hittable(enemy: int) -> bool:
	return is_used[enemy] == 1 and (mortal[enemy] == 1 or shot_label[enemy] >= 0) and dying[enemy] == 0 and is_waiting[enemy] == 0 and radius[enemy] > 0

# Test for an enemy that takes damage: a boss doesn't during a timeout card
# (it still hurts to touch), and nobody does while they talk
func can_be_shot(enemy: int) -> bool:
	return is_hittable(enemy) and not dialogue.stops_game() and not (is_boss[enemy] == 1 and is_survival(card_of(enemy)))

# Test for a timeout card: captured by surviving it
func is_survival(card: int) -> bool:
	return spell_type[card] == ECLNames.CardTypes.TIMEOUT

# Test for a Last Word, by any of the bosses: no timer, no bombs, and a hit ends it
func is_last_word() -> bool:
	return spell_type.has(ECLNames.CardTypes.LAST_WORD)

# First enemy touching a circle
func enemy_at(x: int, y: int, r: int) -> int:
	var i := -1
	while true:
		i = is_used.find(1, i + 1)
		if i == -1:
			break
		if not is_hittable(i) or role[i] != Role.ENEMY:   # objects and items don't hurt
			continue
		var ddx := x_pos[i] - x
		var ddy := y_pos[i] - y
		var reach := radius[i] + r
		if ddx * ddx + ddy * ddy <= reach * reach:
			return i
	return -1

# Damages an enemy
func damage(enemy: int, amount: int) -> void:
	if can_be_shot(enemy):
		var owner := bar_owner(enemy)
		hp[owner] = maxi(hp[owner] - amount, mini(hp[owner], next_phase_hp(owner)))
		if shot_label[enemy] >= 0:
			shot_damage[enemy] += amount

# Kills an enemy (runs its death code if it has one)
func kill(enemy: int) -> void:
	kills.append_array([x_pos[enemy], y_pos[enemy], drop_power[enemy], drop_points[enemy], is_boss[enemy], drop_pieces[enemy]])
	delete_slaves(enemy)
	if death_label[enemy] < 0:
		delete_enemy(enemy)
		return
	dying[enemy] = 1
	note_fall(enemy)
	stop_threads(enemy)
	clear_player_code(enemy)
	start_thread(enemy, death_label[enemy])

# ---------------------------------------------------------------------------
# Teams of bosses (ETB)
# ---------------------------------------------------------------------------

# How many of the team's bosses are still on the field, the ones leaving too
func count_team() -> int:
	var count := 0
	for i in GameBoard.MAX_ENEMIES:
		count += int(is_used[i] == 1 and in_team[i] == 1)
	return count

# A boss's attack ends this frame: another one can't end it anymore
func note_fall(enemy: int) -> void:
	is_sharing[enemy] = 0
	if in_team[enemy] and team_state[card_slot[enemy]] == TeamState.FIGHTING:
		team_state[card_slot[enemy]] = TeamState.FALLING

# A boss's attack stopped: it waits for the others, or it was its last one
func put_down(enemy: int, was_last: bool) -> void:
	team_state[card_slot[enemy]] = TeamState.OUT if was_last else TeamState.DOWN
	stop_moving(enemy)
	is_waiting[enemy] = int(not was_last)
	if team_rule != ECLNames.TeamRules.ONE_DOWN:
		return
	for other in GameBoard.MAX_ENEMIES:
		if is_used[other] and in_team[other] and is_sharing[other] == 0 and team_state[card_slot[other]] == TeamState.FIGHTING \
				and hp[other] > next_attack_hp(other):   # (or else it was shot down too)
			cut_attack(other)

# Ends a boss's attack because another one is down: no bonus, nothing dropped
func cut_attack(enemy: int) -> void:
	is_card_cut[card_slot[enemy]] = 1
	end_spell(card_slot[enemy])
	drop_power[enemy] = 0
	drop_points[enemy] = 0
	drop_pieces[enemy] = 0
	end_attack(enemy)

# When all the attacks are over, what they left goes; when every boss is
# ready, the next ones start together
func step_team() -> void:
	step_host()
	if team_size == 0 or team_state.has(TeamState.FIGHTING) or team_state.has(TeamState.FALLING):
		return
	if is_round_on:
		is_round_on = false
		team_clears += 1
		areas.clear()
		terrain.clear_walls()
		stop_all_player_effects()
	if not team_state.has(TeamState.DOWN) and not team_state.has(TeamState.READY):
		team_size = 0   # they're all out
		team_state.fill(TeamState.NONE)
		return
	if team_state.has(TeamState.DOWN) or not (is_team_started or find_enemy(team_leader) == -1):
		return
	team_round += 1
	is_round_on = true
	for i in GameBoard.MAX_ENEMIES:
		if is_used[i] and in_team[i] and team_state[card_slot[i]] == TeamState.READY:
			team_state[card_slot[i]] = TeamState.FIGHTING
			is_waiting[i] = 0

# A boss's next attack is one the whole team shares (ETA): the first one there
# brings who runs it
func share_attack(enemy: int, address: int) -> void:
	if in_team[enemy] == 0:
		ScriptReport.error("ETA: this boss isn't in a team", "a TeamCard needs a boss who is in a team")
		return
	if find_enemy(team_host) == -1:
		var host := spawn(Vector2i(x_pos[enemy], y_pos[enemy]), maxi(hp[enemy], 1), 0, 0, 0)
		if host == -1:
			report_no_room()
			return
		set_ecl_script(host, scripts[enemy], address)
		role[host] = Role.OBJECT
		sprite[host] = -1
		team_host = enemy_number(host)
	is_sharing[enemy] = 1

# Who runs the shared attack stays midway between the bosses, and goes if they
# all left. Its end runs even once they fell
func step_host() -> void:
	var host := find_enemy(team_host)
	if host == -1 or dying[host] == 1:
		return
	var count := is_sharing.count(1)
	if count == 0:
		end_spell(card_slot[host])
		delete_enemy(host)
		return
	var sum_x := 0
	var sum_y := 0
	for i in GameBoard.MAX_ENEMIES:
		if is_sharing[i]:
			sum_x += x_pos[i]
			sum_y += y_pos[i]
	@warning_ignore("integer_division")
	x_pos[host] = sum_x / count
	@warning_ignore("integer_division")
	y_pos[host] = sum_y / count

# The HP of the shared attack, 0 once it's over
func shared_hp() -> int:
	var host := find_enemy(team_host)
	return 0 if host == -1 else hp[host]

# Whose HP an enemy's health bar is: its own, or the shared attack's
func bar_owner(enemy: int) -> int:
	var host := find_enemy(team_host) if is_sharing[enemy] else -1
	return enemy if host == -1 else host

# The card an enemy's attack has
func card_of(enemy: int) -> int:
	return card_slot[bar_owner(enemy)]

# The number of the team's boss with a card. For a boss who isn't in a team:
# itself (is_own), or nobody
func team_boss(enemy: int, card: int, is_own: bool) -> int:
	var number := enemy_number(enemy)
	if in_team[enemy] == 0 and number != team_leader and number != team_host:
		return number if is_own else 0
	for i in GameBoard.MAX_ENEMIES:
		if is_used[i] and in_team[i] and card_slot[i] == card:
			return enemy_number(i)
	return 0

# Stops every effect on the player (PCL)
func stop_all_player_effects() -> void:
	if player == null:
		return
	for effect in PlayerState.Effect.size():
		player.stop_effect(effect)
	release_player()

# HP where the enemy's next attack starts: its next threshold that isn't quiet, or 0
func next_attack_hp(enemy: int) -> int:
	for k in range(enemy * MAX_THRESHOLDS, (enemy + 1) * MAX_THRESHOLDS):
		if threshold_label[k] >= 0 and threshold_quiet[k] == Threshold.ATTACK:
			return threshold_hp[k]
	return 0

# The HP no shot can go under: where the attack's next phase starts, or none
func next_phase_hp(enemy: int) -> int:
	for k in range(enemy * MAX_THRESHOLDS, (enemy + 1) * MAX_THRESHOLDS):
		if threshold_label[k] >= 0 and threshold_quiet[k] >= Threshold.PHASE:
			return threshold_hp[k]
	return NO_PHASE

# A phase starts (EPS): its boss can be hurt again
func start_phase(enemy: int) -> void:
	var base := enemy * MAX_THRESHOLDS
	if threshold_label[base] >= 0 and threshold_quiet[base] == Threshold.HELD:
		remove_thresholds(enemy, 1)

# Test for a boss who fell to its first threshold (one that isn't held)
func is_threshold_reached(enemy: int) -> bool:
	var first := enemy * MAX_THRESHOLDS
	return threshold_label[first] >= 0 and hp[enemy] <= threshold_hp[first] and threshold_quiet[first] != Threshold.HELD

# Which threshold counts when the HP fell past several at once: the first one
# that isn't quiet (the next attack), or else the last
func reached_threshold(enemy: int) -> int:
	var base := enemy * MAX_THRESHOLDS
	var k := 0
	while threshold_quiet[base + k] == Threshold.QUIET and k + 1 < MAX_THRESHOLDS \
			and threshold_label[base + k + 1] >= 0 and hp[enemy] <= threshold_hp[base + k + 1]:
		k += 1
	return k

# The HP fell to threshold number `reached`: its code runs alone (the next
# boss phase, or an on_hp). The thresholds before it are skipped
func cross_threshold(enemy: int, reached := 0) -> void:
	var base := enemy * MAX_THRESHOLDS
	var label := threshold_label[base + reached]
	var kind := threshold_quiet[base + reached]
	if kind == Threshold.PHASE:
		cross_phase(enemy, reached)
		return
	remove_thresholds(enemy, reached + 1)
	if kind == Threshold.QUIET:
		stop_threads(enemy)
		start_thread(enemy, label)
		return
	kills.append_array([x_pos[enemy], y_pos[enemy], drop_power[enemy], drop_points[enemy], is_boss[enemy], drop_pieces[enemy]])
	delete_slaves(enemy)
	note_fall(enemy)
	stop_threads(enemy)
	clear_player_code(enemy)   # the next attack has its own
	start_thread(enemy, label)

# The HP fell to a phase of the attack: the HP stays there until it starts
# (EPS), and its slaves go. No items: it's the same attack
func cross_phase(enemy: int, reached: int) -> void:
	var first := enemy * MAX_THRESHOLDS
	var label := threshold_label[first + reached]
	hp[enemy] = threshold_hp[first + reached]
	var past := reached   # the on_hp at the same HP are over too
	while past + 1 < MAX_THRESHOLDS and threshold_label[first + past + 1] >= 0 \
			and threshold_quiet[first + past + 1] == Threshold.QUIET and threshold_hp[first + past + 1] >= hp[enemy]:
		past += 1
	remove_thresholds(enemy, past)
	threshold_hp[first] = hp[enemy]
	threshold_label[first] = label
	threshold_quiet[first] = Threshold.HELD
	bar_cards[enemy] += 1   # the bar's next color
	kills.append_array([x_pos[enemy], y_pos[enemy], 0, 0, is_boss[enemy], 0])   # (its effect)
	delete_slaves(enemy)
	stop_threads(enemy)
	start_thread(enemy, label)

# Removes the first thresholds: the next ones move up
func remove_thresholds(enemy: int, count: int) -> void:
	var base := enemy * MAX_THRESHOLDS
	for k in MAX_THRESHOLDS:
		var from := k + count
		var there := from < MAX_THRESHOLDS
		threshold_hp[base + k] = threshold_hp[base + from] if there else 0
		threshold_label[base + k] = threshold_label[base + from] if there else -1
		threshold_quiet[base + k] = threshold_quiet[base + from] if there else 0

# Forgets the code an enemy runs when something happens to the player (EPL), and on messages (EMS)
func clear_player_code(enemy: int) -> void:
	draw_label[enemy] = -1
	for k in PLAYER_EVENTS:
		player_label[enemy * PLAYER_EVENTS + k] = -1
		player_task[enemy * PLAYER_EVENTS + k] = 0
	for k in MAX_MESSAGES:
		message_label[enemy * MAX_MESSAGES + k] = -1

# Starts the code waiting for what just happened to the player (EPL)
func run_player_code() -> void:
	var i := is_used.find(1)
	while i != -1:
		for k in PLAYER_EVENTS:
			var slot := i * PLAYER_EVENTS + k
			if player_events & (1 << k) != 0 and player_label[slot] >= 0 and find_task(i, player_task[slot]) == -1:
				player_task[slot] = task_number(start_thread(i, player_label[slot]))
		i = is_used.find(1, i + 1)
	player_events = 0

# The messages sent during the last frame are heard: starts the code waiting
# for them (EMS). The enemies that come in during this frame don't hear them
func run_message_code() -> void:
	messages = next_messages
	next_messages = PackedInt32Array()
	if messages.is_empty():
		return
	var i := is_used.find(1)
	while i != -1:
		for k in range(i * MAX_MESSAGES, (i + 1) * MAX_MESSAGES):
			if message_label[k] >= 0 and message_wanted[k] in messages:
				start_thread(i, message_label[k])
		i = is_used.find(1, i + 1)

# Starts the code of what the player touches (once each time) and of what was
# shot. An item is picked up
func run_touch_code() -> void:
	var is_alive := player.state == PlayerState.State.ALIVE
	var is_hit := player.state == PlayerState.State.HIT   # an enemy's on_touch runs even if touching it hurts
	var i := is_used.find(1)
	while i != -1:
		if shot_damage[i] > 0:
			if shot_label[i] >= 0 and dying[i] == 0:
				var t := start_thread(i, shot_label[i])
				if t != -1:
					t_vars[t * LOCAL_VARS] = shot_damage[i]
			shot_damage[i] = 0
		if (touch_label[i] >= 0 or role[i] == Role.ITEM) and dying[i] == 0:
			var can_touch := is_alive or (is_hit and role[i] == Role.ENEMY)
			var to_x := player.x_pos - x_pos[i]
			var to_y := player.y_pos - y_pos[i]
			var reach := radius[i] + player.hitbox_radius
			var touches := can_touch and to_x * to_x + to_y * to_y <= reach * reach
			if not touches and wall_width[i] > 0 and can_touch:   # a wall keeps the player out: touching its sides counts
				@warning_ignore("integer_division")
				touches = absi(to_x) <= wall_width[i] / 2 + TerrainState.PLAYER_SIZE and absi(to_y) <= wall_height[i] / 2 + TerrainState.PLAYER_SIZE
			if touches and is_touched[i] == 0:
				if role[i] == Role.ITEM:
					pick_up(i)
				else:
					start_thread(i, touch_label[i])
			is_touched[i] = int(touches)
		i = is_used.find(1, i + 1)

# An item is picked up: its on_collect runs alone, then it's gone
func pick_up(enemy: int) -> void:
	play_sound(ECLNames.Sounds.ITEM)
	if touch_label[enemy] < 0:
		delete_enemy(enemy)
		return
	dying[enemy] = 1
	sprite[enemy] = -1
	stop_threads(enemy)
	clear_player_code(enemy)
	start_thread(enemy, touch_label[enemy])

# Something on the map came close to the field (TerrainState)
func bring_in_from_map(packed: int, pos: Vector2i, p_hp: int) -> void:
	var e := spawn_scripted(packed, pos, p_hp, [], false)
	if e == -1:
		return
	is_anchored[e] = 1
	prepare(e)

# The level ends: what belongs to it goes away. Not the one that ends it, whose
# script goes on, nor what's already going (an item picked up, a death)
func clear_level(caller: int) -> void:
	if terrain.map == -1:
		return
	for e in GameBoard.MAX_ENEMIES:
		if is_used[e] and is_anchored[e] and dying[e] == 0 and e != caller:
			delete_enemy(e)

# Runs the start of its script right away (EclActions.run_setup)
func prepare(_enemy: int) -> void:
	pass

# Clears an enemy's thresholds
func clear_thresholds(enemy: int) -> void:
	for k in MAX_THRESHOLDS:
		threshold_hp[enemy * MAX_THRESHOLDS + k] = 0
		threshold_label[enemy * MAX_THRESHOLDS + k] = -1
		threshold_quiet[enemy * MAX_THRESHOLDS + k] = 0

# Adds a threshold, highest HP first
func add_threshold(enemy: int, at_hp: int, label: int, kind := Threshold.ATTACK) -> void:
	var base := enemy * MAX_THRESHOLDS
	if threshold_label[base + MAX_THRESHOLDS - 1] >= 0:
		ScriptReport.error("ETH: more than %d thresholds on one bar" % MAX_THRESHOLDS, "more than %d on_hp or on_phase waiting on one health bar, with its next attacks: this one is ignored" % MAX_THRESHOLDS)
		return
	var k := MAX_THRESHOLDS - 1
	while k > 0 and (threshold_label[base + k - 1] < 0 or threshold_hp[base + k - 1] < at_hp):
		if threshold_label[base + k - 1] >= 0:
			threshold_hp[base + k] = threshold_hp[base + k - 1]
			threshold_label[base + k] = threshold_label[base + k - 1]
			threshold_quiet[base + k] = threshold_quiet[base + k - 1]
		k -= 1
	threshold_hp[base + k] = at_hp
	threshold_label[base + k] = label
	threshold_quiet[base + k] = kind

# Forgets the code waiting for a time of this card (ETT): a new timer, or its end
func clear_alarms(card: int) -> void:
	for k in range(alarm_card.size() - 1, -1, -1):
		if alarm_card[k] == card:
			remove_alarm(k)

func remove_alarm(k: int) -> void:
	alarm_enemy.remove_at(k)
	alarm_card.remove_at(k)
	alarm_time.remove_at(k)
	alarm_label.remove_at(k)

# Adds code to run when its timer falls to a time, the most time left first
func add_alarm(enemy: int, time: int, label: int) -> void:
	if alarm_card.count(card_slot[enemy]) >= MAX_ALARMS:
		ScriptReport.error("ETT: more than %d at once" % MAX_ALARMS, "more than %d on_time_left waiting: this one is ignored" % MAX_ALARMS)
		return
	var k := 0
	while k < alarm_time.size() and alarm_time[k] >= time:
		k += 1
	alarm_enemy.insert(k, enemy_number(enemy))
	alarm_card.insert(k, card_slot[enemy])
	alarm_time.insert(k, time)
	alarm_label.insert(k, label)

# The first of an enemy's alarms, if the timer fell to its time, or -1
func due_alarm(enemy: int) -> int:
	var k := alarm_enemy.find(enemy_number(enemy))
	return k if k != -1 and spell_timer[alarm_card[k]] <= alarm_time[k] else -1

# The timer fell to its time: its code runs alone, like a quiet threshold
func run_alarm(enemy: int, k: int) -> void:
	var label := alarm_label[k]
	remove_alarm(k)
	stop_threads(enemy)
	start_thread(enemy, label)

# ---------------------------------------------------------------------------
# Stages
# ---------------------------------------------------------------------------

# Starts a stage script
func start_stage(path: String) -> bool:
	var id := ECLParser.load_ecl(path)
	if id == -1:
		return false
	return start_stage_script(id * ECLScripts.SCRIPT_SHIFT)

# The same from a script already loaded: its number and where it starts
@warning_ignore("integer_division")
func start_stage_script(packed: int) -> bool:
	var e := spawn(Vector2i.ZERO, 0, 0, 0, 0)
	if e == -1:
		return false
	stage_script = packed
	is_stage[e] = 1
	sprite[e] = -1
	set_ecl_script(e, packed / ECLScripts.SCRIPT_SHIFT, packed % ECLScripts.SCRIPT_SHIFT)
	stage_enemy = e
	stage_gen = generation[e]
	return true

# Test for the end of the stage
func stage_finished() -> bool:
	if stage_enemy == -1:
		return false
	return is_used[stage_enemy] == 0 or generation[stage_enemy] != stage_gen or not has_threads(stage_enemy)

# ---------------------------------------------------------------------------
# Shots (all use the current thread's bullet settings)
# ---------------------------------------------------------------------------

# Fires one bullet
func fire(enemy: int, from: Vector2i, bullet_angle: int, bullet_speed: int) -> void:
	var random_angle := get_cfg(BulletManager.CFG_RANDOM_ANGLE)
	if random_angle > 0:
		bullet_angle += random_range(-random_angle, random_angle)
	var random_speed := get_cfg(BulletManager.CFG_RANDOM_SPEED)
	if random_speed > 0:
		bullet_speed = maxi(bullet_speed + random_range(-random_speed, random_speed), 0)
	bullet_manager.fire_volley(from, PackedInt32Array([bullet_angle]), PackedInt32Array([bullet_speed]), bullet_cfg, cur * CFG, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])
	if t_mirror[cur] > 0:
		bullet_manager.fire_volley(mirror_point(enemy, from), PackedInt32Array([mirror_angle(bullet_angle)]), PackedInt32Array([bullet_speed]), mirror_cfg(), 0, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])

# Fires a volley
func fire_many(enemy: int, from: Vector2i, angles: PackedInt32Array, speeds: PackedInt32Array) -> void:
	var random_angle := get_cfg(BulletManager.CFG_RANDOM_ANGLE)
	var random_speed := get_cfg(BulletManager.CFG_RANDOM_SPEED)
	if random_angle > 0 or random_speed > 0:
		for k in angles.size():
			if random_angle > 0:
				angles[k] += random_range(-random_angle, random_angle)
			if random_speed > 0:
				speeds[k] = maxi(speeds[k] + random_range(-random_speed, random_speed), 0)
	bullet_manager.fire_volley(from, angles, speeds, bullet_cfg, cur * CFG, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])
	if t_mirror[cur] > 0:
		for k in angles.size():
			angles[k] = mirror_angle(angles[k])
		bullet_manager.fire_volley(mirror_point(enemy, from), angles, speeds, mirror_cfg(), 0, enemy, generation[enemy], t_src_bullet[cur], t_src_gen[cur])

# ---------------------------------------------------------------------------
# Mirrored shots (MIR): flipped left to right around the enemy
# ---------------------------------------------------------------------------

# An angle, flipped
@warning_ignore("integer_division")
static func mirror_angle(a: int) -> int:
	return (GameBoard.ANGLE_UNIT / 2 - a) & GameBoard.ANGLE_MASK

# A place, flipped around the enemy (in a bullet event: around the bullet)
func mirror_point(enemy: int, at: Vector2i) -> Vector2i:
	return Vector2i(2 * (t_origin_x[cur] if t_has_origin[cur] else x_pos[enemy]) - at.x, at.y)

# The thread's bullet setup, flipped: what turns turns the other way
func mirror_cfg() -> PackedInt32Array:
	var cfg := bullet_cfg.slice(cur * CFG, cur * CFG + CFG)
	for key in [BulletManager.CFG_TURN, BulletManager.CFG_ORBIT_SPIN, BulletManager.CFG_TRAIL_ANGLE]:
		cfg[key] = -cfg[key]
	cfg[BulletManager.CFG_GRAVITY_ANGLE] = mirror_angle(cfg[BulletManager.CFG_GRAVITY_ANGLE])
	match cfg[BulletManager.CFG_ROT_MODE]:
		ECLNames.Rotation.FIXED:
			cfg[BulletManager.CFG_ROT_VALUE] = mirror_angle(cfg[BulletManager.CFG_ROT_VALUE])
		ECLNames.Rotation.AIMED:
			cfg[BulletManager.CFG_ROT_VALUE] = -cfg[BulletManager.CFG_ROT_VALUE]
		ECLNames.Rotation.SPIN:
			cfg[BulletManager.CFG_ROT_MODE] = ECLNames.Rotation.SPIN_R
		ECLNames.Rotation.SPIN_R:
			cfg[BulletManager.CFG_ROT_MODE] = ECLNames.Rotation.SPIN
	var walls := cfg[BulletManager.CFG_WALLS]
	if (walls & ECLNames.Walls.SIDES) in [ECLNames.Walls.LEFT, ECLNames.Walls.RIGHT]:
		cfg[BulletManager.CFG_WALLS] = walls ^ ECLNames.Walls.SIDES
	for s in cfg[BulletManager.CFG_STEP_COUNT]:
		var step := BulletManager.CFG_STEPS + s * BulletManager.STEP_SIZE
		match cfg[step]:
			ECLNames.Steps.CURVE, ECLNames.Steps.TURN:
				cfg[step + 2] = -cfg[step + 2]
			ECLNames.Steps.ANGLE:
				cfg[step + 2] = mirror_angle(cfg[step + 2])
			ECLNames.Steps.FOLLOW:
				cfg[step + 3] = -cfg[step + 3]
	return cfg

# How many bullets of a volley are worth computing: there's no room for more,
# whatever number the script gives
static func volley_size(amount: int) -> int:
	return clampi(amount, 0, GameBoard.MAX_BULLETS)

@warning_ignore("integer_division")
# Fires a ring
func fire_ring(enemy: int, amount: int, offset: int, bullet_speed: int) -> void:
	if amount <= 0:
		return
	var angles := PackedInt32Array()
	var speeds := PackedInt32Array()
	angles.resize(volley_size(amount))
	speeds.resize(volley_size(amount))
	for n in volley_size(amount):
		angles[n] = n * GameBoard.ANGLE_UNIT / amount + offset
		speeds[n] = bullet_speed
	fire_many(enemy, Vector2i(origin_x(enemy), origin_y(enemy)), angles, speeds)

@warning_ignore("integer_division")
# Fires a fan
func fire_fan(enemy: int, amount: int, center: int, spread: int, bullet_speed: int) -> void:
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	if amount == 1:
		fire(enemy, from, center, bullet_speed)
	elif amount > 1:
		var first := center - spread / 2
		var angles := PackedInt32Array()
		var speeds := PackedInt32Array()
		angles.resize(volley_size(amount))
		speeds.resize(volley_size(amount))
		for n in volley_size(amount):
			angles[n] = first + n * spread / (amount - 1)
			speeds[n] = bullet_speed
		fire_many(enemy, from, angles, speeds)

# Fires the outline of a polygon (corners = 1 a point) or a star (2: an outer
# one, then an inner one, at inner / 256 of it). Each bullet's speed is its
# distance to the center, so the shape grows and stays sharp
@warning_ignore("integer_division")
func fire_outline(enemy: int, points: int, per_side: int, start: int, corner_speed: int, inner: int, corners: int) -> void:
	var sides := points * corners
	if points <= 0 or per_side <= 0:
		return
	var angles := PackedInt32Array()
	var speeds := PackedInt32Array()
	for side in volley_size(sides):
		if angles.size() >= GameBoard.MAX_BULLETS:
			break
		var a := outline_corner(side, sides, corners, start, corner_speed, inner)
		var b := outline_corner(side + 1, sides, corners, start, corner_speed, inner)
		for n in volley_size(per_side):
			var x := a.x + (b.x - a.x) * n / per_side
			var y := a.y + (b.y - a.y) * n / per_side
			angles.append(Math.iatan2(x, y))
			speeds.append(Math.isqrt(x * x + y * y) / OUTLINE_DETAIL)
	fire_many(enemy, Vector2i(origin_x(enemy), origin_y(enemy)), angles, speeds)

const OUTLINE_DETAIL := 64   # corners are measured this much finer than units: slow shapes stay straight

# Corner number k of an outline, as a velocity times OUTLINE_DETAIL
@warning_ignore("integer_division")
func outline_corner(k: int, sides: int, corners: int, start: int, corner_speed: int, inner: int) -> Vector2i:
	var length := corner_speed * OUTLINE_DETAIL
	if corners == 2 and k % 2 == 1:
		length = length * inner / BulletManager.NORMAL_SCALE
	var a := start + k * GameBoard.ANGLE_UNIT / sides
	return Vector2i(Math.icos(a) * length / GameBoard.TRIG_SCALE, Math.isin(a) * length / GameBoard.TRIG_SCALE)

# Fires a wall: bullets on a line across their direction, but around the gap
@warning_ignore("integer_division")
func fire_wall(enemy: int, amount: int, direction: int, wall_width: int, bullet_speed: int, gap: int, gap_at: Vector2i) -> void:
	var from := Vector2i(origin_x(enemy), origin_y(enemy))
	var along := Vector2i(Math.icos(direction - GameBoard.QUARTER_TURN), Math.isin(direction - GameBoard.QUARTER_TURN))
	# Where the gap is on the line, from its middle
	var hole := ((gap_at.x - from.x) * along.x + (gap_at.y - from.y) * along.y) / GameBoard.TRIG_SCALE
	for n in volley_size(amount):
		var at := wall_width * n / (amount - 1) - wall_width / 2 if amount > 1 else 0
		if absi(at - hole) * 2 >= gap:
			fire(enemy, from + Vector2i(along.x * at / GameBoard.TRIG_SCALE, along.y * at / GameBoard.TRIG_SCALE), direction, bullet_speed)

# ---------------------------------------------------------------------------
# Curves (BEZ, CRV, SPC)
# ---------------------------------------------------------------------------

const CURVE_STEPS := 64   # straight pieces the curve is measured with (more = more even spacing)
const SHAPE_STEPS := 128  # the same for a CRV, which can turn more
const MAX_SAMPLES := 64   # curves kept in shape_samples

# CRV curves already measured: a curve only depends on its values, so this
# changes nothing but the time it takes (NOT in the game state)
var shape_samples := {}

# The thread's CRV curve, measured like sample_curve
func sample_shape(enemy: int) -> Array:
	return measure_shape(enemy, t_curve.slice(cur * CURVE_SIZE, (cur + 1) * CURVE_SIZE))

# A curve that a label computes (its Shape values), measured
@warning_ignore("integer_division")
func measure_shape(enemy: int, shape: PackedInt32Array) -> Array:
	var key := [level, shape]
	if not shape_samples.has(key):
		var times := PackedInt32Array()
		for k in SHAPE_STEPS + 1:
			times.append(shape[Shape.START] + (shape[Shape.END] - shape[Shape.START]) * k / SHAPE_STEPS)
		var points := shape_points(enemy, shape, times)
		var xs := PackedInt32Array()
		var ys := PackedInt32Array()
		for k in SHAPE_STEPS + 1:
			xs.append(points[2 * k])
			ys.append(points[2 * k + 1])
		if shape_samples.size() >= MAX_SAMPLES:
			shape_samples.clear()
		shape_samples[key] = measure_curve(xs, ys)
	return shape_samples[key]

# A curve from its points: [xs, ys, the length along it at each point, the
# distance of its farthest point]
static func measure_curve(xs: PackedInt32Array, ys: PackedInt32Array) -> Array:
	var lengths := PackedInt32Array([0])
	var far := 0
	for k in xs.size():
		far = maxi(far, Math.isqrt(xs[k] * xs[k] + ys[k] * ys[k]))
		if k > 0:
			var lx := xs[k] - xs[k - 1]
			var ly := ys[k] - ys[k - 1]
			lengths.append(lengths[k - 1] + Math.isqrt(lx * lx + ly * ly))
	return [xs, ys, lengths, far]

# The thread's BEZ curve as CURVE_STEPS + 1 points, measured (from where it fires)
func sample_curve(_enemy: int) -> Array:
	return sample_bezier(t_curve.slice(cur * CURVE_SIZE, (cur + 1) * CURVE_SIZE))

# A cubic Bezier from its 4 points (x y), measured
@warning_ignore("integer_division")
static func sample_bezier(p: PackedInt32Array) -> Array:
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	xs.resize(CURVE_STEPS + 1)
	ys.resize(CURVE_STEPS + 1)
	var s := CURVE_STEPS
	var cube := s * s * s
	for k in CURVE_STEPS + 1:
		var u := s - k
		# Bernstein weights (sum: s^3)
		var w0 := u * u * u
		var w1 := 3 * u * u * k
		var w2 := 3 * u * k * k
		var w3 := k * k * k
		xs[k] = (w0 * p[0] + w1 * p[2] + w2 * p[4] + w3 * p[6]) / cube
		ys[k] = (w0 * p[1] + w1 * p[3] + w2 * p[5] + w3 * p[7]) / cube
	return measure_curve(xs, ys)

# Adds a step to the bullet setup (BSQ)
func add_step(kind: int, frames: int, a: int, b: int) -> void:
	var count := get_cfg(BulletManager.CFG_STEP_COUNT)
	if count >= BulletManager.MAX_STEPS:
		ScriptReport.error("too many BSQ steps (%d at most), use BRS to clear them" % BulletManager.MAX_STEPS, "a bullet has %d steps at most: the rest is ignored" % BulletManager.MAX_STEPS)
		return
	var base := BulletManager.CFG_STEPS + count * BulletManager.STEP_SIZE
	set_cfg(base, kind)
	set_cfg(base + 1, frames)
	set_cfg(base + 2, a)
	set_cfg(base + 3, b)
	set_cfg(BulletManager.CFG_STEP_COUNT, count + 1)

# Adds a FOLLOW step: a measured curve, as a path
func add_path_step(curve: Array, frames: int) -> void:
	var path := store_path(curve)
	if path != -1:
		add_step(ECLNames.Steps.FOLLOW, maxi(frames, 1), path, 1)

# The number of a curve among the bullets' paths: the same one again if it's
# there, or the place of one that nothing follows anymore. -1 if there's no room
@warning_ignore("integer_division")
func store_path(curve: Array) -> int:
	var xs: PackedInt32Array = curve[0]
	var ys: PackedInt32Array = curve[1]
	var lengths: PackedInt32Array = curve[2]
	var last := xs.size() - 1
	var points := PackedInt32Array()
	for n in BulletState.PATH_STEPS + 1:
		var at := lengths[last] * n / BulletState.PATH_STEPS
		var k := clampi(lengths.bsearch(at) - 1, 0, last - 1)
		var piece := maxi(lengths[k + 1] - lengths[k], 1)
		points.append(xs[k] - xs[0] + (xs[k + 1] - xs[k]) * (at - lengths[k]) / piece)
		points.append(ys[k] - ys[0] + (ys[k + 1] - ys[k]) * (at - lengths[k]) / piece)
	var b := bullet_manager
	var size := BulletState.PATH_SIZE
	var count := b.paths.size() / size
	for path in count:
		if b.paths.slice(path * size, (path + 1) * size) == points:
			return path
	if count < BulletState.MAX_PATHS:
		b.paths.append_array(points)
		return count
	var used := {}
	for i in GameBoard.MAX_BULLETS:
		if b.is_used[i]:
			note_paths(b.step_lists, b.step_list[i] * BulletState.MAX_STEPS * BulletState.STEP_SIZE, b.step_count[i], used)
	for t in t_active.size():
		if t_active[t]:
			note_paths(bullet_cfg, t * CFG + BulletState.CFG_STEPS, bullet_cfg[t * CFG + BulletState.CFG_STEP_COUNT], used)
	for path in count:
		if not used.has(path):
			for k in size:
				b.paths[path * size + k] = points[k]
			return path
	ScriptReport.error("bullets follow more than %d different curves at once" % BulletState.MAX_PATHS)
	return -1

# Notes the paths that a list of steps follows
func note_paths(steps: PackedInt32Array, from: int, count: int, used: Dictionary) -> void:
	for k in count:
		var step := from + k * BulletState.STEP_SIZE
		if steps[step] == ECLNames.Steps.FOLLOW:
			used[steps[step + 2]] = true

# Fires bullet n of amount, spaced evenly by length along a sampled curve.
# A closed curve (ends on its start) leaves no double bullet at the join
@warning_ignore("integer_division")
func fire_on_curve(enemy: int, curve: Array, n: int, amount: int, bullet_speed: int, direction: int, turn: int) -> void:
	var xs: PackedInt32Array = curve[0]
	var ys: PackedInt32Array = curve[1]
	var lengths: PackedInt32Array = curve[2]
	var steps := xs.size() - 1
	var total := lengths[steps]
	var closed := xs[0] == xs[steps] and ys[0] == ys[steps]
	var at := 0
	if amount == 1:
		at = total / 2
	elif closed:
		at = total * n / amount
	else:
		at = total * n / (amount - 1)
	# The piece holding that length, and the spot on it
	var k := clampi(lengths.bsearch(at) - 1, 0, steps - 1)
	var piece := lengths[k + 1] - lengths[k]
	var x := xs[k]
	var y := ys[k]
	if piece > 0:
		x += (xs[k + 1] - xs[k]) * (at - lengths[k]) / piece
		y += (ys[k + 1] - ys[k]) * (at - lengths[k]) / piece
	# The curve's direction there (the first piece that isn't a point)
	var tangent := 0
	for j in range(k, steps):
		if xs[j + 1] != xs[j] or ys[j + 1] != ys[j]:
			tangent = Math.iatan2(xs[j + 1] - xs[j], ys[j + 1] - ys[j])
			break
	var ox := origin_x(enemy)
	var oy := origin_y(enemy)
	x += ox
	y += oy
	var bullet_angle := turn
	match direction:
		ECLNames.CurveDirections.ACROSS:
			bullet_angle += tangent + GameBoard.QUARTER_TURN
		ECLNames.CurveDirections.ALONG:
			bullet_angle += tangent
		ECLNames.CurveDirections.OUTWARD, ECLNames.CurveDirections.EXPAND:
			if x != ox or y != oy:
				bullet_angle += Math.iatan2(x - ox, y - oy)
			else:
				bullet_angle += tangent + GameBoard.QUARTER_TURN
			if direction == ECLNames.CurveDirections.EXPAND:
				# The farthest point flies at SPEED, the others in proportion: the shape grows
				var far: int = curve[3]
				var d := Math.isqrt((x - ox) * (x - ox) + (y - oy) * (y - oy))
				bullet_speed = bullet_speed * d / far if far > 0 else 0
		ECLNames.CurveDirections.AT_PLAYER:
			bullet_angle += Math.iatan2(player.x_pos - x, player.y_pos - y)
	fire(enemy, Vector2i(x, y), bullet_angle, bullet_speed)

# ---------------------------------------------------------------------------
# Screen effects
# ---------------------------------------------------------------------------

# Changes an effect on a layer (SLE)
func set_layer_effect(layer: int, effect: int, value: int, frames: int) -> void:
	if layer < 0 or layer >= ECLNames.Layers.size() or effect < 0 or effect >= LAYER_DEFAULTS.size():
		ScriptReport.error("SLE: unknown layer %d or effect %d" % [layer, effect], "unknown layer %d or effect %d" % [layer, effect])
		return
	var k := layer * LAYER_DEFAULTS.size() + effect
	if effect != ECLNames.LayerFx.FX_HUE:
		value = maxi(value, 0)
	layer_target[k] = value
	layer_frames[k] = maxi(frames, 0)
	if frames <= 0:
		layer_value[k] = value

# Notes something to draw this frame. values: its places and sizes, in units
func add_drawing(kind: Drawing, values: Array[int], color: int, opacity: int, on_top: bool, number := 0, text := "") -> void:
	if drawings.size() >= MAX_DRAWINGS:
		return
	var in_px := PackedFloat32Array()
	for v in values:
		in_px.append(v / float(GameBoard.UNIT))
	drawings.append({ "kind": kind, "values": in_px, "color": color, "opacity": opacity, "on_top": on_top, "number": number, "text": text })

# Changes a screen effect (SCR)
func set_screen(effect: int, value: int, frames: int) -> void:
	if effect < 0 or effect >= SCREEN_EFFECTS:
		ScriptReport.error("SCR: unknown effect %d" % effect, "unknown screen effect %d" % effect)
		return
	if effect == ECLNames.Screen.DARK:
		value = DARK_OFF if value <= 0 else value
	elif effect == ECLNames.Screen.FLIP_X or effect == ECLNames.Screen.FLIP_Y:
		value = FLIP_FULL if value != 0 else 0
	if effect == ECLNames.Screen.SHAKE:
		# Starts at full strength at once, then dies down over FRAMES (0: keeps shaking)
		screen_value[effect] = maxi(value, 0)
		screen_target[effect] = 0
		screen_frames[effect] = maxi(frames, 0)
	elif frames <= 0:
		screen_value[effect] = value
		screen_frames[effect] = 0
	else:
		screen_target[effect] = value
		screen_frames[effect] = frames

# ---------------------------------------------------------------------------
# Sound
# ---------------------------------------------------------------------------

# The highest volume, and the furthest a pitch or a speed goes (SoundPlayer
# can't do much more without the sound falling apart)
const MAX_VOLUME := 1024         # 4x
const SLOWEST_SOUND := 64        # 0.25x, also the lowest pitch
const FASTEST_SOUND := 1024      # 4x, also the highest pitch

# Plays a sound (once per frame: the first one asked is played). 256 = as it
# is. The pitch doesn't change how long it lasts, nor the speed its pitch
func play_sound(sound: int, volume := NORMAL_SOUND, pitch := NORMAL_SOUND, speed := NORMAL_SOUND) -> void:
	if sound < 0 or sound >= AssetList.sounds.size():
		ScriptReport.error("SFX: unknown sound %d" % sound, "unknown sound %d" % sound)
		return
	if not sound in sounds:
		sounds.append(sound)
		sound_settings.append_array([clampi(volume, 0, MAX_VOLUME), clampi(pitch, SLOWEST_SOUND, FASTEST_SOUND), clampi(speed, SLOWEST_SOUND, FASTEST_SOUND)])

# Changes the music (-1 = silence); the one before fades out over some frames
func play_music(track: int, fade: int) -> void:
	if track < -1 or track >= AssetList.music.size():
		ScriptReport.error("MUS: unknown music %d" % track, "unknown music %d" % track)
		return
	music = track
	music_fade = maxi(fade, 0)
	music_serial += 1
	music_time = 0
