extends "res://tests/test_group.gd"
# The rules of the game: hitboxes, bosses, stopped time, types of cards, the bomb.

# A test game for the hitbox tests
func hitbox_game() -> GameState:
	var game := GameState.new(1)
	game.player.x_pos = 192 * GameBoard.UNIT
	game.player.y_pos = 300 * GameBoard.UNIT
	game.player.invincible = 0
	return game

# Places a still bullet
func still_bullet(game: GameState, type: int, dx: int, size: int = BulletState.NORMAL_SCALE, spawn: int = 0) -> int:
	var spec := BulletSpec.new()
	spec.type = type
	spec.scale = size
	spec.spawn_frames = spawn
	return game.bullets.spawn(Vector2i(game.player.x_pos + dx, game.player.y_pos), 0, 0, spec.to_row())

# Fails if false
func check(ok: bool, what: String) -> void:
	if not ok:
		fail("hitbox: " + what)

# Hitboxes hit at the exact distance
func measure_edge(type: int) -> float:
	var sheet := BulletCatalog.get_texture(type).get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var cell := BulletCatalog.get_cell_size(type)
	var far := 0.0
	var middle: Vector2 = Vector2.ONE * cell / 2.0 + BulletCatalog.MIDDLES.get(type, Vector2.ZERO)
	for color in ECLNames.BulletColors.size():
		var at := Vector2i(BulletCatalog.get_region(type, color).position)
		for y in cell:
			for x in cell:
				if sheet.get_pixel(at.x + x, at.y + y).a >= 0.25:
					far = maxf(far, maxf(absf(x + 0.5 - middle.x), absf(y + 0.5 - middle.y)) + 0.5)
	return far

func test_hitbox(_cards: PackedStringArray) -> void:
	var pr := PlayerState.new().hitbox_radius
	check(pr == roundi(2.3 * GameBoard.UNIT), "player hitbox is %d units, not 2.3 px" % pr)
	var types := ECLNames.BulletTypes.keys()
	var checked := 0
	for t in types.size():
		var r: int = BulletCatalog.HITBOX[t]
		check(BulletCatalog.TYPES[t][3] == measure_edge(t), "%s: its picture goes %s px from its middle, TYPES says %s" % [types[t], measure_edge(t), BulletCatalog.TYPES[t][3]])
		check(r == roundi(float(BulletCatalog.TYPES[t][2]) * GameBoard.UNIT), "%s: HITBOX %d doesn't match TYPES" % [types[t], r])
		for size in [BulletState.NORMAL_SCALE, BulletState.NORMAL_SCALE * 2, BulletState.NORMAL_SCALE / 2]:
			var reach: int = r * size / BulletState.NORMAL_SCALE + pr
			for d in [reach, reach + 1, -reach, reach - 1]:
				var game := hitbox_game()
				var slot := still_bullet(game, t, d, size)
				check(game.bullets.radius[slot] == r, "%s: spawned with radius %d, not %d" % [types[t], game.bullets.radius[slot], r])
				var want := absi(d) <= reach
				var got := game.rules.graze_and_hit()
				check(got == want, "%s size %d at %d units (reach %d): hit %s, expected %s" % [types[t], size, d, reach, got, want])
				# the graze ring: anything within GRAZE_RADIUS + r that doesn't hit grazes
				if not want:
					check(game.player.graze == 1, "%s at %d units: no graze" % [types[t], d])
				checked += 1
		# Still spawning (BSP): can't hit even dead center, then can
		var g2 := hitbox_game()
		still_bullet(g2, t, 0, BulletState.NORMAL_SCALE, 8)
		check(not g2.rules.graze_and_hit(), "%s: hit while spawning" % types[t])
		for f in 8:
			g2.bullets.step()
		check(g2.rules.graze_and_hit(), "%s: no hit after spawning" % types[t])

	# BST resets BHB: a big orb with BHB px(10), then rice from the same thread
	var path := "user://hitbox_test_card.txt"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("BST BIG_ORB RED NONE
BHB px(10)
SPA $X $Y 0 0
BST RICE RED
SPA $X $Y 0 0
BHB px(3)
SPA $X $Y 0 0
PAU 999
")
	file.close()
	var game: GameState = Scenario.create(path, false)
	check(game != null, "the BST / BHB test card doesn't compile")
	if game != null:
		for f in 3:
			game.advance()
		var radii := PackedInt32Array()
		var used := game.bullets.is_used
		for i in used.size():
			if used[i]:
				radii.append(game.bullets.radius[i])
		var big := BulletCatalog.HITBOX[ECLNames.BulletTypes.BIG_ORB]
		var rice := BulletCatalog.HITBOX[ECLNames.BulletTypes.RICE]
		check(radii == PackedInt32Array([10 * GameBoard.UNIT, rice, 3 * GameBoard.UNIT]),
				"BST / BHB: radii %s, expected [%d, %d, %d]" % [radii, 10 * GameBoard.UNIT, rice, 3 * GameBoard.UNIT])

	# Lasers: a horizontal beam 20 px wide, d units above the player:
	# harmless while warning, then hits within half its width (+ the player's
	# hitbox), round caps at the ends
	var hw := 10 * GameBoard.UNIT
	var lreach := hw + pr
	for d in [lreach, lreach + 1, lreach - 1]:
		var lg := hitbox_game()
		var p := lg.player
		var l := lg.lasers.spawn_fixed(Vector2i(p.x_pos - 100 * GameBoard.UNIT, p.y_pos - d), 0, 200 * GameBoard.UNIT, hw * 2, 5, 60, 0, BulletSpec.new().to_row(), 0, -1, 0, false, 0, 8)
		check(l != -1, "laser didn't spawn")
		check(not lg.lasers.hits(p.x_pos, p.y_pos, pr), "laser hits while still a warning line")
		for f in 5:
			lg.lasers.step()
		var want: bool = d <= lreach
		check(lg.lasers.hits(p.x_pos, p.y_pos, pr) == want, "beam at %d units (reach %d): expected hit %s" % [d, lreach, want])
		# past its start, in line with it: the round cap, same reach
		var sx := p.x_pos - 100 * GameBoard.UNIT
		check(lg.lasers.hits(sx - lreach, p.y_pos - d, pr), "beam cap doesn't hit at its reach")
		check(not lg.lasers.hits(sx - lreach - 1, p.y_pos - d, pr), "beam cap hits past its reach")

	# Enemy bodies: radius 16 px
	for d in [16 * GameBoard.UNIT + pr, 16 * GameBoard.UNIT + pr + 1]:
		var eg := hitbox_game()
		var p := eg.player
		eg.enemies.spawn(Vector2i(p.x_pos + d, p.y_pos), 100, 0, 16 * GameBoard.UNIT, 0)
		var want: bool = d <= 16 * GameBoard.UNIT + pr
		check((eg.enemies.enemy_at(p.x_pos, p.y_pos, pr) != -1) == want, "enemy body at %d units: expected hit %s" % [d, want])

	# Getting hit: HIT (deathbomb window), DEAD for RESPAWN_DELAY, back at the spawn point
	var dg := hitbox_game()
	still_bullet(dg, ECLNames.BulletTypes.ORB, 0)
	var dp := dg.player
	dp.infinite_lives = true
	dg.rules.check_hits()
	check(dp.state == PlayerState.State.HIT, "touching a bullet didn't hit")
	for f in dp.character.deathbomb_frames:
		dg.rules.check_hits()
	check(dp.state == PlayerState.State.DEAD, "not DEAD after the deathbomb window (state %d)" % dp.state)
	check(dg.bullets.is_used.find(1) == -1, "bullets not cleared on death")
	for f in PlayerState.RESPAWN_DELAY - 1:
		dg.rules.check_hits()
	check(dp.state == PlayerState.State.DEAD, "respawned too early")
	dg.rules.check_hits()
	check(dp.state == PlayerState.State.ALIVE and dp.x_pos == PlayerState.SPAWN_X and dp.invincible == PlayerState.RESPAWN_INVINCIBLE,
			"not respawned after RESPAWN_DELAY (state %d)" % dp.state)
	print("  %d bullet positions over %d types, BST / BHB, lasers, enemy bodies, death timing checked" % [checked, types.size()])

# ---------------------------------------------------------------------------
# boss: the whole boss fights (BOSS_FIGHTS), never hit (the player is kept
# invincible), following the boss sideways: idle, every attack times out in
# order with no bonus; shooting, every attack ends on HP and every card is
# captured. Both
# runs must finish the stage with every item gone and every card's life piece
# taken. Plus one bar holding a non-spell and two cards.
# ---------------------------------------------------------------------------

# Thresholds and bar sections
func test_bar_thresholds() -> void:
	var path := "user://bar_test_card.txt"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("""EHP 3000
ETH 1000 second
ETH 2000 first
idle:
PAU 999
JMP idle
first:
CRD 600 First "Card"
JMP idle
second:
CRD 600 Second "Card"
JMP idle
""")
	file.close()
	var game: GameState = Scenario.create(path, false)
	if game == null:
		fail("boss: the threshold test card doesn't compile")
		return
	var e := game.enemies
	var b := e.is_boss.find(1)
	var base := b * EnemyState.MAX_THRESHOLDS
	game.advance()
	var got := []
	got.append([e.threshold_hp[base], e.threshold_hp[base + 1], e.threshold_label[base + 2], e.bar_cards[b], e.spell_name[0]])
	for step in 2:
		e.damage(b, 1000)
		game.advance()
		game.advance()
		got.append([e.threshold_hp[base], e.threshold_label[base] >= 0, e.bar_cards[b], e.spell_name[0], e.hp[b]])
	var want := [[2000, 1000, -1, 0, ""], [1000, true, 1, "First \"Card\"", 2000], [0, false, 2, "Second \"Card\"", 1000]]
	if var_to_str(got) != var_to_str(want):
		fail("boss: one bar, a non-spell + 2 cards: got %s, expected %s" % [got, want])
	else:
		print("  ok one bar with a non-spell and 2 cards (2 thresholds)")

# The boss fights: each played idle (every attack times out, no bonus) and
# shooting under the boss (every card captured). Each card drops a life piece.
# The boss fights to play, e.g.
#	{
#		"path": "res://ecl/stages/my_boss.txt", "name": "the ENA name",
#		"phases": ["timer", "Sign \"Card Name\"", ...],   # "timer" = a non-spell
#		"bars": [1, 1, 0],    # ECR during each phase
#		"minutes": 5,         # optional: how long the idle run may take
#	},
const BOSS_FIGHTS := []
# Plays every boss fight
func test_boss(_cards: PackedStringArray) -> void:
	test_bar_thresholds()
	for fight in BOSS_FIGHTS:
		for shooting in [false, true]:
			play_boss_fight(fight, shooting)

# Plays one boss fight
func play_boss_fight(fight: Dictionary, shooting: bool) -> void:
	var what := "%s, %s" % [fight.path.get_file(), "shooting" if shooting else "idle"]
	var game := GameState.new(12345)
	if not game.enemies.start_stage(fight.path):
		fail("boss: %s doesn't load" % fight.path)
		return
	var p := game.player
	p.infinite_lives = true
	p.power = PlayerState.MAX_POWER
	var phases := []
	var phase_key := ""
	var bars_seen := []
	var captures := 0
	var last_bonus_timer := 0
	var finished := -1
	var minutes: int = fight.get("minutes", 5)
	for f in 60 * 60 * minutes:
		# Both runs follow the boss sideways (to catch what it drops where it
		# ends an attack); only the shooting run shoots
		var input := PlayerState.IN_SHOT if shooting else 0
		for i in GameBoard.MAX_ENEMIES:
			if game.enemies.is_used[i] and game.enemies.is_boss[i]:
				var dx: int = game.enemies.x_pos[i] - p.x_pos
				input |= PlayerState.IN_RIGHT if dx > 2 * GameBoard.UNIT else (PlayerState.IN_LEFT if dx < -2 * GameBoard.UNIT else 0)
		p.invincible = 2
		game.step(input)
		var e := game.enemies
		# An attack can follow the last one in the same frame (HP thresholds)
		var key := ((e.spell_name[0] if e.spell_active[0] else "timer") if e.spell_frames[0] > 0 else "")
		if key != "" and key != phase_key:
			phases.append(key)
			bars_seen.append(e.boss_bars[0])
		phase_key = key
		if p.bonus_timer > last_bonus_timer:
			captures += 1
		last_bonus_timer = p.bonus_timer
		if e.stage_finished():
			finished = f
			break
	var cards := 0
	for phase in fight.phases:
		if phase != "timer":
			cards += 1
	if phases != fight.phases:
		fail("boss (%s): phases %s, expected %s" % [what, phases, fight.phases])
	if bars_seen != fight.bars or game.enemies.boss_name[0] != fight.name:
		fail("boss (%s): name '%s', bars left per phase %s, expected '%s' %s" % [what, game.enemies.boss_name[0], bars_seen, fight.name, fight.bars])
	if finished == -1:
		fail("boss (%s): the stage didn't finish in %d minutes" % [what, minutes])
	if captures != (cards if shooting else 0):
		fail("boss (%s): %d cards captured" % [what, captures])
	if game.items.is_used.count(1) != 0:
		fail("boss (%s): %d items left at the end" % [what, game.items.is_used.count(1)])
	@warning_ignore("integer_division")
	var want_lives := mini(p.character.start_lives + p.next_extend + cards / PlayerState.LIFE_PIECES, PlayerState.MAX_LIVES)
	var want_pieces := cards % PlayerState.LIFE_PIECES
	if p.lives != want_lives or p.life_pieces != want_pieces:
		fail("boss (%s): %d lives + %d pieces, expected %d + %d (%d pieces taken)" % [what, p.lives, p.life_pieces, want_lives, want_pieces, cards])
	print("  ok %s: %d phases, %d captures, finished at %.1f s, score %d" % [what, phases.size(), captures, finished / 60.0, p.score])

# tests/stg/time_stop.ir5f: the player too, then everything but them
func test_time_stop(_cards: PackedStringArray) -> void:
	var game = Scenario.create(STG_DIR + "/time_stop.ir5f")
	if game == null:
		fail("time_stop: the script doesn't compile")
		return
	var e: EnemyManager = game.enemies
	var b: BulletManager = game.bullets
	var p: PlayerState = game.player
	p.never_hit = true
	var other: int = e.spawn(Vector2i(50 * 256, 50 * 256), 10, 0, 8 * 256, 128)   # an enemy moving right
	var stopped := [0, 0, 0]      # frames: running, world only, player too
	var ok := true
	for f in 120:
		var was: int = e.time_stop
		var xs := b.x_pos.duplicate()
		var ys := b.y_pos.duplicate()
		var used := b.is_used.duplicate()
		var at := [p.x_pos, e.x_pos[other], e.y_pos[other]]
		game.step((PlayerState.IN_LEFT if f % 20 < 10 else PlayerState.IN_RIGHT) | PlayerState.IN_SHOT)
		stopped[e.time_stop] += 1
		if was == EnemyState.TimeStop.OFF or e.time_stop != was:
			continue
		var i := used.find(1)
		while i != -1:
			if xs[i] != b.x_pos[i] or ys[i] != b.y_pos[i]:
				ok = false   # a bullet moved
			i = used.find(1, i + 1)
		i = b.is_used.find(1)
		while i != -1:
			if b.is_harmless(i):
				ok = false   # a bullet hangs invisible
			i = b.is_used.find(1, i + 1)
		if (p.x_pos == at[0]) != (was == EnemyState.TimeStop.PLAYER_TOO) or e.x_pos[other] != at[1] or e.y_pos[other] != at[2]:
			ok = false
	# 10 knives 2 frames apart; then 20 frames of loop (broken out of) and 10 more
	if not ok or stopped[2] != 20 or stopped[1] != 30:
		fail("time_stop: frames running, world, player too = %s; everything stayed still: %s" % [stopped, ok])
		return
	# The one who stopped time dies: it goes on
	game = Scenario.create(STG_DIR + "/time_stop.ir5f")
	e = game.enemies
	for f in 26:
		game.step(0)
	var was_stopped := e.is_time_stopped()
	e.delete_enemy(e.is_boss.find(1))
	game.step(0)
	if not was_stopped or e.is_time_stopped():
		fail("time_stop: time should go on once whoever stopped it is gone (%s, %s)" % [was_stopped, e.is_time_stopped()])
		return
	# With a card: a rollback in the middle gives the same thing
	var a = Scenario.create("res://tests/cards/stopped_time.ir5f")
	for f in 190:
		a.play_player()
	var middle: bool = a.enemies.is_time_stopped()
	var saved = a.snapshot()
	for f in 200:
		a.play_player()
	var hash_a: int = a.state_hash()
	a.restore(saved)
	for f in 200:
		a.play_player()
	if not middle or a.state_hash() != hash_a:
		fail("time_stop: a rollback while time is stopped differs (stopped then: %s)" % middle)
	else:
		print("  ok time stops for everyone, or all but the player; goes on by itself; rolls back")

# ---------------------------------------------------------------------------
# Timeout cards and Last Words (CTY)
# ---------------------------------------------------------------------------

# A card of each type, played with a given hit / bomb / nothing
func test_card_types(_cards: PackedStringArray) -> void:
	# [card class, what happens, captured, lives lost, bombs used, when it ends]
	var cases := [
		["SpellCard", "nothing", false, 0, 0, "time out"],
		["SpellCard", "shot down", true, 0, 0, "early"],
		["TimeoutCard", "nothing", true, 0, 0, "time out"],
		["TimeoutCard", "shot at", true, 0, 0, "time out"],
		["TimeoutCard", "bomb", false, 0, 1, "time out"],
		["TimeoutCard", "hit", false, 1, 0, "time out"],
		["LastWord", "nothing", false, 0, 0, "never"],
		["LastWord", "shot down", true, 0, 0, "early"],
		["LastWord", "bomb", false, 0, 0, "never"],
		["LastWord", "hit", false, 0, 0, "early"],
		["LastWord", "hit, next attack on the bar", false, 0, 0, "early"],
		["FinalCard", "nothing", false, 0, 0, "never"],
		["FinalCard", "shot down", true, 0, 0, "early"],
		["FinalCard", "bomb", false, 0, 1, "never"],
		["FinalCard", "hit", false, 1, 0, "never"],
	]
	for case in cases:
		var path := "user://card_type_test.ir5f"
		ECLScripts.clear()   # the same path, another script
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string("class Card : %s { name = 'Test'; %s%s\nvoid on_end() { This.boss.ends++; wait(600f); }\n}\n" % [case[0],
				"" if case[0] in StgLibrary.UNTIMED else "time = 3s;", "" if case[0] == "TimeoutCard" else "hp = 500;"]
				+ "class Next : NonSpell { hp = 200; }\nclass Tester : Boss { bars = [[%s]]; int ends = 0; }\n" % ("Card, Next" if case[1].contains("next") else "Card"))
		file.close()
		var game = Scenario.create(path)
		DirAccess.remove_absolute(path)
		if game == null:
			fail("card_types: the test card doesn't compile")
			return
		var p: PlayerState = game.player
		var e: EnemyManager = game.enemies
		var boss: int = e.is_boss.find(1)
		var lives := p.lives
		var bonus := 0
		var ended := -1
		for f in 260:
			var input := 0
			if f == 60:
				match case[1]:
					"shot down", "shot at": e.damage(boss, 500)
					"bomb": input = PlayerState.IN_BOMB
					"hit", "hit, next attack on the bar": game.bullets.spawn(Vector2i(p.x_pos, p.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
			game.step(input)
			bonus = maxi(bonus, p.last_bonus)
			if ended == -1 and f > 2 and not e.spell_active[0]:
				ended = f
		var runs: int = e.variables[boss * EnemyState.SHARED_VARS]
		var got := [bonus > 0, lives - p.lives, p.bombs_used, "never" if ended == -1 else ("early" if ended < 100 else "time out")]
		if got != [case[2], case[3], case[4], case[5]] or runs != int(ended != -1) or (case[1].contains("next") and e.hp[boss] != 200):
			fail("card_types: %s, %s: [captured, lives lost, bombs used, when it ended] = %s at frame %d, on_end ran %d time(s)" % [case[0], case[1], got, ended, runs])
		elif case[0] != "SpellCard" and case[2] and bonus != PlayerRules.FIXED_BONUS:
			fail("card_types: %s: bonus %d, not %d" % [case[0], bonus, PlayerRules.FIXED_BONUS])
		else:
			print("  ok %s, %s" % [case[0], case[1]])

# ---------------------------------------------------------------------------
# Exploding bomb shots (ACC, EXP): Fantasy Seal
# ---------------------------------------------------------------------------

# Bombs with a boss on the field, then with nobody
func test_bomb(_cards: PackedStringArray) -> void:
	for boss_there in [true, false]:
		var game: GameState = Scenario.create("res://ecl/cards/01_petals.ir5f")
		var e := game.enemies
		var s := game.shots
		var b: int = e.is_boss.find(1)
		if boss_there:
			e.x_pos[b] = 192 * GameBoard.UNIT
			e.y_pos[b] = 100 * GameBoard.UNIT
			game.advance()   # it sets its HP
			e.hp[b] = 100000
		else:
			e.delete_enemy(b)
		game.player.never_hit = true
		var exploded := 0
		var first := -1
		var fastest := 0
		var ok := true
		for f in 240:
			var before := e.hp[b]
			game.step(PlayerState.IN_BOMB if f == 1 else 0)
			@warning_ignore("integer_division")
			exploded += s.explosions.size() / 3
			if exploded > 0 and first == -1:
				first = f
			if game.player.bomb_timer > 0:
				for i in PlayerShots.MAX_SHOTS:
					if s.is_used[i]:
						fastest = maxi(fastest, s.speed[i])
			if boss_there and e.hp[b] != before and s.explosions.is_empty():
				ok = false   # hurt without an explosion
		var lost := 100000 - e.hp[b] if boss_there else 0
		if exploded != 8 or not ok or s.is_used.count(1) != 0 or (boss_there and (lost <= 0 or fastest < 4 * GameBoard.UNIT)) \
				or (not boss_there and (first != 180 or fastest > GameBoard.UNIT)):
			fail("bomb: boss %s: %d explosions from frame %d, %d damage, top speed %d, hurt only by explosions: %s" % [boss_there, exploded, first, lost, fastest, ok])
		else:
			print("  ok %s: 8 explosions from frame %d, %d damage, top speed %.1f px" % ["a boss" if boss_there else "nobody", first, lost, fastest / float(GameBoard.UNIT)])
	test_beams()

# Marisa's beams, bursts and slow bomb
func test_beams() -> void:
	var px := GameBoard.UNIT
	var shoot := PlayerState.IN_SHOT
	var game := GameState.new(1, PlayerState.new(Character.load_id("marisa", 1)))
	var p := game.player
	var s := game.shots
	var e := game.enemies
	p.never_hit = true
	p.power = 100
	for f in 10:
		game.step(shoot)
	var beams := range(PlayerShots.MAX_SHOTS).filter(func(i): return s.is_used[i] and s.beam[i] > 0)
	check_beam("one beam for one option", beams.size(), 1)
	if beams.size() != 1:
		return
	# It follows the option
	for f in 20:
		game.step(shoot | PlayerState.IN_LEFT)
	check_beam("it follows", Vector2i(s.x_pos[beams[0]], s.y_pos[beams[0]]), p.option_position(0))
	# Every enemy in it, and not the one beside it
	var ids := []
	for at in [Vector2i(0, -300), Vector2i(0, -200), Vector2i(90, -200)]:
		var id: int = e.spawn(Vector2i(p.x_pos + at.x * px, p.y_pos + at.y * px), 100000, 0, 10 * px, 0, true)
		e.mortal[id] = 1
		ids.append(id)
	s.is_used.fill(0)
	s.restart_script(PlayerShots.SHOT_THREAD)
	s.script_wait[PlayerShots.SHOT_THREAD] = 0
	for f in 9:
		game.step(shoot)
	check_beam("hits everyone in front, 3 times in 9 frames", ids.map(func(id): return 100000 - e.hp[id]), [9, 9, 0])
	# A wall stops it (the box is above the first enemy, below the second)
	check_beam("no wall", e.terrain.beam_reach(100 * px, 400 * px, Math.UP, 640 * px, e), 640 * px)
	e.terrain.is_used[0] = 1
	e.terrain.stops_shots[0] = 1
	for k in 4:
		e.terrain[["x1", "y1", "x2", "y2"][k]][0] = [50, 200, 150, 220][k] * px
	check_beam("a wall", e.terrain.beam_reach(100 * px, 400 * px, Math.UP, 640 * px, e), 180 * px)
	check_beam("a wall beside it", e.terrain.beam_reach(200 * px, 400 * px, Math.UP, 640 * px, e), 640 * px)
	e.terrain.is_used[0] = 0
	# Gone with the button
	game.step(0)
	check_beam("the button is released", range(PlayerShots.MAX_SHOTS).filter(func(i): return s.is_used[i] and s.beam[i] > 0), [])
	# Master Spark: slower, clears what's in front, not what's behind
	p.x_pos = 192 * px
	p.y_pos = 300 * px
	game.step(PlayerState.IN_BOMB)
	var b := e.bullet_manager
	var front: int = b.spawn(Vector2i(192 * px, 100 * px), 0, 0)
	var behind: int = b.spawn(Vector2i(192 * px, 420 * px), 0, 0)
	var x := p.x_pos
	game.step(PlayerState.IN_RIGHT)
	check_beam("slower", p.x_pos - x, p.normal_speed * 77 / 256)
	check_beam("the bullets", [b.is_used[front], b.is_used[behind]], [0, 1])
	for f in 310:
		game.step(0)
	x = p.x_pos
	game.step(PlayerState.IN_RIGHT)
	check_beam("as usual after it", [p.x_pos - x, s.from_bomb.count(1)], [p.normal_speed, 0])
	# Missiles burst, and leave the bullets alone
	game = GameState.new(1, PlayerState.new(Character.load_id("marisa", 0)))
	game.player.never_hit = true
	game.player.power = 100
	e = game.enemies
	var target: int = e.spawn(Vector2i(game.player.x_pos, 100 * px), 100000, 0, 10 * px, 0, true)
	e.mortal[target] = 1
	var kept: int = e.bullet_manager.spawn(Vector2i(game.player.x_pos, 112 * px), 0, 0)
	var bursts := 0
	for f in 90:
		game.step(shoot)
		bursts += game.shots.bursts.size()
	check_beam("missiles burst", [bursts > 0, game.shots.explosions.size(), e.bullet_manager.is_used[kept]], [true, 0, 1])

func check_beam(what: String, got: Variant, wanted: Variant) -> void:
	if got == wanted:
		print("  ok beams: " + what)
	else:
		fail("beams: %s: %s, not %s" % [what, got, wanted])
