extends RefCounted
class_name PlayerRules

# ---------------------------------------------------------------------------
# What happens to the player, every frame (GameState.step):
#   before()   the bomb button, firing the shots
#   after()    shots hitting enemies, bullets / lasers / enemy bodies hitting
#              the player (deathbomb window, death, respawn), grazes, the
#              bomb's effects, items dropped and picked up, spell card bonus,
#              extra lives
# The numbers to tune are the constants below (shared by every character);
# each character's own (speeds, hitbox, lives, bombs, bomb, shots) are in its
# JSON file (Character), the shared player rules at the top of player.gd.
# ---------------------------------------------------------------------------

# --- Shots ---
const SCORE_PER_DAMAGE := 10
const SHOT_DOWN_POINTS := 500                # a bullet with HP shot down

# --- Bomb ---
const CANCEL_POINTS := 100                   # per bullet cleared by a bomb or a captured card
const CLEARED_SHOWN := 200                   # bullets cleared in a frame whose spot is kept for the effects

# Where bullets were cleared this frame by a bomb (x, y pairs, at most
# CLEARED_SHOWN): per-frame output for the effects, not game state
var cleared := PackedInt32Array()
const EXPLOSION_SOUND := ECLNames.Sounds.ENERGY   # a bomb shot exploding (EXP)
const DESPAWN_FRAMES := BulletFades.DESPAWN_NORMAL   # bullets fading out at a spell's end / a death

# --- Graze ---
# (points: PlayerState.RULES)

# --- Items ---
const POWER_SMALL := 5                       # 0.05
const POWER_BIG := 100                       # 1.00
const POWER_FULL_POINTS := 1000              # a power item picked up at full power
const POINT_MAX := 10000                     # a point item above the line (or flying)
const DEATH_DROP := 5                        # power items dropped when dying

# --- Spell card bonus ---
const SPELL_BONUS_BASE := 1000000            # captured: base + time left share of the base
const FIXED_BONUS := SPELL_BONUS_BASE * 2    # timeout card, Last Word or final card captured: always the same
const SPELL_BONUS_SHOW := 180                # frames the HUD shows it
const CAPTURE_COLLECT := 60                  # frames every item flies to the player after a capture

var player: PlayerState
var shots: PlayerShots
var items: Items
var enemies: EnemyManager
var bullets: BulletManager
var lasers: LaserManager

# Bullet generation already grazed, by bullet slot (each bullet grazes once)
var graze_mark: PackedInt32Array

# The spell cards that ended this frame (not game state): [slot, 1 = captured, slot, ...]
var cards_ended := PackedInt32Array()

# Keeps references to the other parts of the game
func _init(p_player: PlayerState, p_shots: PlayerShots, p_items: Items, p_enemies: EnemyManager) -> void:
	player = p_player
	shots = p_shots
	items = p_items
	enemies = p_enemies
	bullets = p_enemies.bullet_manager
	lasers = p_enemies.lasers
	graze_mark.resize(GameBoard.MAX_BULLETS)

# How much of graze_mark a save has to keep (GameState.save_object)
func count_used() -> int:
	return bullets.count_used()

# ---------------------------------------------------------------------------
# Before the enemies: bomb, shots
# ---------------------------------------------------------------------------

# Before the enemies: bombs and shots
func before() -> void:
	var p := player
	if not p.is_playing():
		return
	if enemies.dialogue.stops_game():   # nobody shoots while they talk (a bomb goes on)
		shots.run_shot(p, self, false)
		return
	if p.pressed(PlayerState.IN_BOMB) and p.rule[ECLNames.Rules.CAN_BOMB] != 0 and not enemies.is_last_word() and p.bombs > 0 and p.bomb_timer == 0 and p.state != PlayerState.State.GAME_OVER and p.state != PlayerState.State.DEAD:
		bomb()
	# The shot type's script fires while the button is held
	shots.run_shot(p, self, p.held(PlayerState.IN_SHOT) and p.rule[ECLNames.Rules.CAN_SHOOT] != 0 and p.state == PlayerState.State.ALIVE)

# Notes what happened to the player, for the scripts that react to it (EPL)
func tell_enemies(what: int) -> void:
	enemies.player_events |= 1 << what

# Uses a bomb (also saves a deathbomb)
func bomb() -> void:
	var p := player
	p.bombs -= 1
	p.bombs_used += 1
	tell_enemies(ECLNames.PlayerEvents.PLAYER_BOMB)
	p.bomb_timer = p.character.bomb_frames
	p.invincible = maxi(p.invincible, p.character.bomb_invincible)
	p.state = PlayerState.State.ALIVE   # a bomb right after a hit saves you (deathbomb)
	p.spell_failed.fill(1)
	shots.start_bomb()                  # its script runs from after() on

# ---------------------------------------------------------------------------
# After the enemies and bullets
# ---------------------------------------------------------------------------

# Nothing happens to the player this frame: nothing left to show either
func clear_output() -> void:
	cleared.clear()
	cards_ended.clear()
	shots.fired = 0
	shots.explosions.clear()
	shots.bursts.clear()
	shots.bullet_hits.clear()

# After the enemies and bullets: hits, grazes, items, bonuses
func after() -> void:
	var p := player
	cleared.clear()
	cards_ended.clear()
	# Sounds of before(): played here, because the enemies' step clears the
	# frame's sound list (the bomb's own sounds: SFX in its script)
	if shots.fired > 0:
		enemies.play_sound(ECLNames.Sounds.PLAYER_SHOT)
	if enemies.is_player_stopped():
		after_stopped()
		return
	if p.is_playing():
		var dealt := shots.step(enemies, p)
		if enemies.terrain.has_solid(enemies):
			enemies.terrain.stop_shots(shots, enemies)
		clear_around_shots()
		p.score += dealt * SCORE_PER_DAMAGE
		for k in range(2, shots.bullet_hits.size(), 3):
			p.score += shots.bullet_hits[k] * SHOT_DOWN_POINTS
		if dealt > 0:
			enemies.play_sound(ECLNames.Sounds.DAMAGE)
		bomb_effects()
		clear_explosions()
		check_hits()
	else:
		shots.step(enemies, p)
	drop_items()
	items.step(p, p.y_pos < p.rule[ECLNames.Rules.COLLECT_LINE] or p.bomb_timer > 0 or p.collect_timer > 0, take_item)
	if p.collect_timer > 0:
		p.collect_timer -= 1
	if p.dissolve_timer > 0:
		p.dissolve_timer -= 1
	spell_bonus()
	extends_check()
	if p.invincible > 0:
		p.invincible -= 1
	if p.bonus_timer > 0:
		p.bonus_timer -= 1

# The same while the player is stopped (STP): bullets can still hit, nothing
# of the player's moves or counts down
func after_stopped() -> void:
	shots.explosions.clear()
	shots.bursts.clear()
	shots.bullet_hits.clear()
	if player.state == PlayerState.State.ALIVE:
		check_hits()
	drop_items()
	spell_bonus()
	extends_check()

# While bombing: the bomb's script (what it clears and hurts: CLR, DMG...)
func bomb_effects() -> void:
	var p := player
	if p.bomb_timer == 0:
		return
	p.bomb_timer -= 1
	shots.run_bomb(p, self, true)
	if p.bomb_timer == 0:
		shots.run_bomb(p, self, false)   # the bomb is over: its script stops

# EXP: this frame's explosions clear the bullets and lasers in them
func clear_explosions() -> void:
	var found := shots.explosions
	if found.is_empty():
		return
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	var rs := PackedInt32Array()
	for k in range(0, found.size(), 3):
		xs.append(found[k])
		ys.append(found[k + 1])
		rs.append(found[k + 2])
	clear_circles(xs, ys, rs)
	enemies.play_sound(EXPLOSION_SOUND)

# CLR: removes the bullets and lasers within radius of the player (0 = all),
# scoring CANCEL_POINTS per bullet
func clear_around(radius: int) -> void:
	var p := player
	if radius <= 0:
		p.score += cancel_bullets() * CANCEL_POINTS
		lasers.group_clear(-1)
		return
	clear_circles(PackedInt32Array([p.x_pos]), PackedInt32Array([p.y_pos]), PackedInt32Array([radius]))

# SCL: the shots that clear bullets around them (bomb shots), every frame
@warning_ignore("integer_division")
func clear_around_shots() -> void:
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	var rs := PackedInt32Array()
	var i := shots.is_used.find(1)
	while i != -1:
		if shots.clears[i] > 0:
			# A beam: circles all along it
			for along in range(0, shots.reach[i] + 1, shots.clears[i]):
				xs.append(shots.x_pos[i] + Math.icos(shots.angle[i]) * along / GameBoard.TRIG_SCALE)
				ys.append(shots.y_pos[i] + Math.isin(shots.angle[i]) * along / GameBoard.TRIG_SCALE)
				rs.append(shots.clears[i])
		i = shots.is_used.find(1, i + 1)
	if not xs.is_empty():
		clear_circles(xs, ys, rs)

# The box around a laser's points (units)
func laser_box(l: int) -> Rect2i:
	var a := Vector2i(lasers.x_pos[l], lasers.y_pos[l])
	var box := Rect2i(a, Vector2i.ZERO)
	if lasers.has_points(l):
		for k in lasers.point_count[l]:
			box = box.expand(lasers.point(l, k))
	else:
		box = box.expand(lasers.end_point(l))
	return box

const CLEAR_CELL := 64 * GameBoard.UNIT   # grid cell for clear_circles (circles are listed in the cells they touch)
const WIDE_CIRCLE := 16 * CLEAR_CELL      # over this radius, a circle isn't put in the grid: every bullet checks it

# Removes the bullets and lasers inside any of the circles, scoring
# CANCEL_POINTS per bullet. The circles are sorted into a grid first, so each
# bullet only checks the few circles near it
@warning_ignore("integer_division")
func clear_circles(xs: PackedInt32Array, ys: PackedInt32Array, rs: PackedInt32Array) -> void:
	var grid := {}   # cell -> circles touching it
	var wide := []   # the circles too big for the grid
	for k in xs.size():
		if rs[k] > WIDE_CIRCLE:
			wide.append(k)
			continue
		for cy in range(floori(float(ys[k] - rs[k]) / CLEAR_CELL), floori(float(ys[k] + rs[k]) / CLEAR_CELL) + 1):
			for cx in range(floori(float(xs[k] - rs[k]) / CLEAR_CELL), floori(float(xs[k] + rs[k]) / CLEAR_CELL) + 1):
				var cell := cx * 65536 + cy
				if not grid.has(cell):
					grid[cell] = []
				grid[cell].append(k)
	var count := 0
	var i := bullets.is_used.find(1)
	while i != -1:
		var bx := bullets.x_pos[i]
		var by := bullets.y_pos[i]
		var cell := floori(float(bx) / CLEAR_CELL) * 65536 + floori(float(by) / CLEAR_CELL)
		var near: Array = grid.get(cell, wide) if wide.is_empty() else grid.get(cell, []) + wide
		for k: int in near:
			if (bx - xs[k]) * (bx - xs[k]) + (by - ys[k]) * (by - ys[k]) <= rs[k] * rs[k]:
				bullets.is_used[i] = 0
				count += 1
				if cleared.size() < CLEARED_SHOWN * 2:
					cleared.append(bx)
					cleared.append(by)
				break
		i = bullets.is_used.find(1, i + 1)
	player.score += count * CANCEL_POINTS
	# Lasers: few, checked against every circle near their bounding box
	var l := lasers.is_used.find(1)
	while l != -1:
		var box := laser_box(l)
		var half := lasers.current_width(l) / 2
		for k in xs.size():
			var grow := rs[k] + half
			if xs[k] < box.position.x - grow or xs[k] > box.end.x + grow or ys[k] < box.position.y - grow or ys[k] > box.end.y + grow:
				continue
			var near := lasers.nearest_point(l, xs[k], ys[k])
			var reach := rs[k] + lasers.current_width(l) / 2
			if (near.x - xs[k]) * (near.x - xs[k]) + (near.y - ys[k]) * (near.y - ys[k]) <= reach * reach:
				lasers.is_used[l] = 0
				break
		l = lasers.is_used.find(1, l + 1)

# DMG: damages every enemy that can be shot within radius of the player
# (0 = the whole field); bosses take boss_amount
func damage_around(amount: int, boss_amount: int, radius: int) -> void:
	var p := player
	var is_shared_hit := false   # the bosses who share an attack: only once
	var e := enemies.is_used.find(1)
	while e != -1:
		if enemies.can_be_shot(e) and not (is_shared_hit and enemies.is_sharing[e]):
			var reach := radius + enemies.radius[e]
			var dx := enemies.x_pos[e] - p.x_pos
			var dy := enemies.y_pos[e] - p.y_pos
			var is_kept := enemies.is_anchored[e] == 1 and enemies.is_far(e)   # off the screen, in its level
			if (radius <= 0 and not is_kept) or dx * dx + dy * dy <= reach * reach:
				enemies.damage(e, boss_amount if enemies.is_boss[e] else amount)
				is_shared_hit = is_shared_hit or enemies.is_sharing[e] == 1
		e = enemies.is_used.find(1, e + 1)

# Clears every bullet
func cancel_bullets() -> int:
	var count := bullets.is_used.count(1)
	if count > 0:
		var i := bullets.is_used.find(1)
		while i != -1 and cleared.size() < CLEARED_SHOWN * 2:
			cleared.append(bullets.x_pos[i])
			cleared.append(bullets.y_pos[i])
			i = bullets.is_used.find(1, i + 1)
		bullets.group_clear(-1)
	return count

# Bullets, lasers and enemy bodies against the hitbox; bullets near it graze
@warning_ignore("integer_division")
# Checks for hits and grazes
func check_hits() -> void:
	var p := player
	if p.state == PlayerState.State.HIT and enemies.is_last_word():
		dissolve_spell()   # hit just before the Last Word began
		return
	if p.state == PlayerState.State.HIT:
		p.state_timer -= 1
		if p.state_timer <= 0:
			die()
		return
	if p.state == PlayerState.State.DEAD:
		p.state_timer -= 1
		if p.state_timer <= 0:
			respawn()
		return
	var is_struck := p.is_struck
	p.is_struck = false
	var hit: bool
	var laser_hit := false
	var grazed := p.graze
	if bullets.core_pools():
		# Bullets and lasers in one call (BulletCore.player_check)
		var found := core_check(lasers)
		hit = found.y != 0
		laser_hit = found.z != 0
	else:
		hit = graze_and_hit_gd()
		laser_hit = not hit and lasers.hits(p.x_pos, p.y_pos, p.hitbox_radius)
	if p.graze > grazed:
		tell_enemies(ECLNames.PlayerEvents.PLAYER_GRAZE)
	if not p.is_vulnerable() or enemies.dialogue.stops_game():
		return
	if hit or laser_hit or is_struck or enemies.terrain.is_crushed or enemies.enemy_at(p.x_pos, p.y_pos, p.hitbox_radius) != -1:
		if enemies.is_last_word():
			dissolve_spell()
			return
		p.state = PlayerState.State.HIT
		p.state_timer = p.character.deathbomb_frames
		enemies.play_sound(ECLNames.Sounds.DEAD)

# Dissolve Spell: hit during a Last Word. The card ends with no bonus, but no
# life is lost
func dissolve_spell() -> void:
	var p := player
	p.state = PlayerState.State.ALIVE
	p.spell_failed.fill(1)
	p.invincible = PlayerState.RESPAWN_INVINCIBLE
	p.dissolve_timer = SPELL_BONUS_SHOW
	p.bonus_timer = 0
	enemies.dissolve_spell()
	enemies.play_sound(ECLNames.Sounds.DEAD)

# Grazes and bullet hit, in C++ or GDScript
func graze_and_hit() -> bool:
	if bullets.core_pools():
		return core_check(null).y != 0
	return graze_and_hit_gd()

# Calls for BulletCore.player_check
func core_check(p_lasers: LaserManager) -> Vector3i:
	var p := player
	var found: Vector3i = ClassDB.class_call_static(&"BulletCore", &"player_check", bullets, p_lasers, self,
			p.x_pos, p.y_pos, p.hitbox_radius, p.character.graze_radius,
			Math.sin_table, BulletManager.CORE_CONSTANTS)
	if found.x > 0:
		p.graze += found.x
		p.score += found.x * p.rule[ECLNames.Rules.GRAZE_POINTS]
		enemies.play_sound(ECLNames.Sounds.GRAZE)
	return found

@warning_ignore("integer_division")
# (GDSCRIPT TWIN) Grazes and bullet hit
func graze_and_hit_gd() -> bool:
	var p := player
	var used := bullets.is_used
	var xs := bullets.x_pos
	var ys := bullets.y_pos
	var radii := bullets.radius
	var scales := bullets.scale
	var ages := bullets.age
	var spawning := bullets.spawn_frames
	var gens := bullets.generation
	var px := p.x_pos
	var py := p.y_pos
	var hit := false
	var graze_radius := p.character.graze_radius
	var i := -1
	while true:
		i = used.find(1, i + 1)   # next bullet (find skips the free slots natively)
		if i == -1:
			break
		# A box test on plain ints before anything else, as wide as the bullet
		var r := radii[i] * scales[i] / BulletState.NORMAL_SCALE
		var graze_reach := graze_radius + r
		var ddx := px - xs[i]
		if ddx > graze_reach or ddx < -graze_reach:
			continue
		var ddy := py - ys[i]
		if ddy > graze_reach or ddy < -graze_reach:
			continue
		if not Ghosts.can_hit(ages[i], spawning[i]):
			continue
		var d2 := ddx * ddx + ddy * ddy
		if d2 > graze_reach * graze_reach:
			continue
		var hit_reach := p.hitbox_radius + r
		if d2 <= hit_reach * hit_reach:
			hit = true
		elif graze_mark[i] != gens[i]:
			graze_mark[i] = gens[i]
			p.graze += 1
			p.score += p.rule[ECLNames.Rules.GRAZE_POINTS]
			enemies.play_sound(ECLNames.Sounds.GRAZE)
	return hit

# Die
func die() -> void:
	var p := player
	p.deaths += 1
	p.spell_failed.fill(1)
	tell_enemies(ECLNames.PlayerEvents.PLAYER_HIT)
	var lost := mini(p.power, p.rule[ECLNames.Rules.DEATH_POWER_LOSS])
	p.power -= lost
	if lost > 0:
		items.drop(Items.Kind.POWER, DEATH_DROP, p.x_pos, p.y_pos - 32 * GameBoard.UNIT)
	bullets.group_cancel(-1, DESPAWN_FRAMES)
	lasers.group_clear(-1)
	if p.lives == 0 and not p.infinite_lives:
		p.state = PlayerState.State.GAME_OVER
		return
	if not p.infinite_lives:
		p.lives -= 1
	p.bombs = maxi(p.bombs, p.character.start_bombs)
	# Gone for a moment before coming back (check_hits counts it down)
	p.state = PlayerState.State.DEAD
	p.state_timer = PlayerState.RESPAWN_DELAY

# Goes on after a game over, where it was: new lives and bombs, full power, and
# the score starts again from 0
func use_continue() -> void:
	var p := player
	if not p.can_continue():
		return
	p.continues += 1
	p.lives = p.character.start_lives
	p.bombs = p.character.start_bombs
	p.power = PlayerState.MAX_POWER
	p.score = 0
	p.next_extend = 0
	p.spell_failed.fill(1)
	bullets.group_cancel(-1, DESPAWN_FRAMES)
	lasers.group_clear(-1)
	respawn()

# Comes back after dying
func respawn() -> void:
	var p := player
	p.state = PlayerState.State.ALIVE
	p.x_pos = PlayerState.SPAWN_X
	p.y_pos = PlayerState.SPAWN_Y
	p.stay_in_area()
	p.invincible = PlayerState.RESPAWN_INVINCIBLE

# Spawns enemy drops
func drop_items() -> void:
	var k := enemies.kills
	var size := EnemyState.KILL_SIZE
	@warning_ignore("integer_division")
	for n in k.size() / size:
		var at := n * size
		var x := k[at]
		var y := k[at + 1]
		var power_items := k[at + 2]
		var point_items := k[at + 3]
		if k[at + 4] == 1 and power_items > 0:
			# A boss phase: one big power item instead of 5 small ones
			items.drop(Items.Kind.BIG_POWER, power_items / 5, x, y)
			power_items %= 5
		items.drop(Items.Kind.POWER, power_items, x, y)
		items.drop(Items.Kind.POINT, point_items, x - 16 * GameBoard.UNIT if power_items > 0 else x, y)
		items.drop(Items.Kind.LIFE_PIECE, k[at + 5], x + 16 * GameBoard.UNIT, y)

# Items.step() calls this for each item picked up
@warning_ignore("integer_division")
# Checks for the effect of an item
func take_item(kind: int, full: bool, y: int) -> void:
	var p := player
	enemies.play_sound(ECLNames.Sounds.ITEM)
	match kind:
		Items.Kind.POWER:
			add_power(POWER_SMALL)
		Items.Kind.BIG_POWER:
			add_power(POWER_BIG)
		Items.Kind.FULL_POWER:
			add_power(PlayerState.MAX_POWER)
		Items.Kind.BOMB:
			p.bombs = mini(p.bombs + 1, PlayerState.MAX_BOMBS)
		Items.Kind.LIFE:
			p.lives = mini(p.lives + 1, PlayerState.MAX_LIVES)
			enemies.play_sound(ECLNames.Sounds.ONE_UP)
		Items.Kind.LIFE_PIECE:
			# LIFE_PIECES of them make a life (none collected while the lives are full)
			if p.lives < PlayerState.MAX_LIVES:
				p.life_pieces += 1
				if p.life_pieces >= PlayerState.LIFE_PIECES:
					p.life_pieces = 0
					p.lives += 1
					enemies.play_sound(ECLNames.Sounds.ONE_UP)
		Items.Kind.POINT:
			p.score += point_value(full, y)

@warning_ignore("integer_division")
# Adds power, or points when it's full
func add_power(amount: int) -> void:
	var p := player
	if p.power >= PlayerState.MAX_POWER:
		p.score += POWER_FULL_POINTS
		return
	var before := p.power
	p.power = mini(p.power + amount, PlayerState.MAX_POWER)
	# A new milestone (every full 1.00, where a new option appears)
	if p.power / PlayerState.POWER_PER_OPTION > before / PlayerState.POWER_PER_OPTION:
		enemies.play_sound(ECLNames.Sounds.POWER_UP)

# Full value above the collection line, down to half at the bottom; in tens
@warning_ignore("integer_division")
# Checks value of a point item
func point_value(full: bool, y: int) -> int:
	var line := player.rule[ECLNames.Rules.COLLECT_LINE]
	if full or y <= line or line >= GameBoard.FIELD_HEIGHT:
		return POINT_MAX
	var below := clampi(y - line, 0, GameBoard.FIELD_HEIGHT - line)
	var value := POINT_MAX - POINT_MAX / 2 * below / (GameBoard.FIELD_HEIGHT - line)
	return value / 10 * 10

# When a spell card ends (boss shot down or timer out), its bullets fade out
# (despawn effect) and its lasers go. Captured (ended without the player dying
# or bombing, before its timer ran out): a bonus, and its bullets turn into points.
@warning_ignore("integer_division")
# What capturing the card is worth with `timer` frames left of `frames`
# (the HUD shows it live)
@warning_ignore("integer_division")
# Spell capture checks
static func capture_bonus(timer: int, frames: int, type := 0) -> int:
	if type != ECLNames.CardTypes.REGULAR:
		return FIXED_BONUS
	var bonus := SPELL_BONUS_BASE
	if frames > 0:
		bonus += SPELL_BONUS_BASE * timer / frames
	return bonus / 10 * 10

# Follows the spell cards, one per boss, to give their bonus when they end
func spell_bonus() -> void:
	# In a team, the bullets go when every attack is over, not with each card
	var is_over := player.team_clears_seen != enemies.team_clears
	var is_team := is_over or enemies.team_size > 0
	var cancelled := 0
	if is_over:
		player.team_clears_seen = enemies.team_clears
		cancelled = clear_field()
	for card in EnemyState.MAX_CARDS:
		if follow_card(card, is_team) and is_team:
			player.is_team_captured = true
	if is_over:   # one card captured is enough for the bullets' points
		if player.is_team_captured:
			player.score += cancelled * CANCEL_POINTS
		player.is_team_captured = false

# Follows one of them. Whether it was just captured
func follow_card(card: int, is_team: bool) -> bool:
	var p := player
	var e := enemies
	var is_captured := false
	if e.spell_active[card] and p.spell_seen[card] and e.spell_serial[card] != p.spell_serial_seen[card]:
		is_captured = end_card(card, false, is_team)   # a card that ended with the next one declared in the same frame (HP thresholds)
	if e.spell_active[card]:
		if not p.spell_seen[card]:
			p.spell_seen[card] = 1
			p.spell_failed[card] = 0
			p.spell_serial_seen[card] = e.spell_serial[card]
			p.spell_frames_seen[card] = e.spell_frames[card]
			if e.spell_type[card] == ECLNames.CardTypes.LAST_WORD:
				p.bomb_timer = 0   # a bomb still going can't help here
				shots.stop_bomb()
		p.spell_type_seen[card] = e.spell_type[card]
		p.bonus_lost_seen[card] = int(e.is_bonus_lost[card] == 1 or (e.spell_goal[card] != "" and e.goal_reached[card] == 0))
		p.spell_timer_seen[card] = e.spell_timer[card]
		if not e.spell_timed_out[card]:
			return is_captured
		if not e.is_survival(card):
			p.spell_failed[card] = 1
			return is_captured
		e.end_spell(card)   # survived: captured right now
	if p.spell_seen[card]:
		is_captured = end_card(card, e.spell_timed_out[card] == 1 and p.spell_type_seen[card] == ECLNames.CardTypes.REGULAR, is_team)
	return is_captured

# End of a spell card. Whether it's captured
func end_card(card: int, timed_out: bool, is_team: bool) -> bool:
	var p := player
	p.spell_seen[card] = 0
	var cancelled := 0 if is_team else clear_field()
	if enemies.is_card_cut[card] or p.spell_failed[card] or p.bonus_lost_seen[card] or timed_out or not p.is_playing():
		cards_ended.append_array([card, 0])
		return false
	cards_ended.append_array([card, 1])
	var bonus := capture_bonus(p.spell_timer_seen[card], p.spell_frames_seen[card], p.spell_type_seen[card])
	p.score += bonus + cancelled * CANCEL_POINTS
	p.collect_timer = CAPTURE_COLLECT
	p.last_bonus = bonus
	p.bonus_timer = SPELL_BONUS_SHOW
	enemies.play_sound(ECLNames.Sounds.BONUS)
	return true

# Every bullet fades out and the lasers go; how many bullets there were
func clear_field() -> int:
	var cancelled := bullets.group_cancel(-1, DESPAWN_FRAMES)
	lasers.group_clear(-1)
	return cancelled

# Gives an extra life at each score threshold
func extends_check() -> void:
	var p := player
	while p.next_extend < PlayerState.EXTENDS.size() and p.score >= PlayerState.EXTENDS[p.next_extend]:
		p.next_extend += 1
		if p.lives < PlayerState.MAX_LIVES:
			p.lives += 1
		enemies.play_sound(ECLNames.Sounds.ONE_UP)
