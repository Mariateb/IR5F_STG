extends RefCounted

# ---------------------------------------------------------------------------
# Health bars, and fights with several bosses: played without a window, by a
# player who doesn't move. Run by the stg tests.
# ---------------------------------------------------------------------------

var problems := PackedStringArray()

# Plays everything; the problems it found, none if it's all right
func run() -> PackedStringArray:
	check_health_bars()
	check_all_down()
	check_one_down()
	check_bonus_lost()
	check_time_out()
	check_alone()
	check_mistakes()
	for kind in ["NonSpell", "SpellCard", "TimeoutCard", "LastWord", "FinalCard"]:
		check_shared(kind)
	check_shared_time_out()
	check_last_word_hit()
	check_shared_left()
	check_bosses()
	check_shared_mistakes()
	check_phases()
	check_phase_strong_hit()
	check_phases_hit()
	check_shared_phases()
	check_phase_mistakes()
	return problems

func fail(text: String) -> void:
	problems.append(text)

# Compiles a stage and starts it, null if it has mistakes
func start(title: String, script: String) -> GameState:
	var path := "user://stg_boss_%d.ir5f" % script.hash()   # scripts are kept by path
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(script)
	file.close()
	var game := GameState.new(12345)
	var ok := game.enemies.start_stage(path)
	DirAccess.remove_absolute(path)
	if not ok:
		fail("%s: it doesn't compile" % title)
		return null
	game.player.never_hit = true
	return game

func step(game: GameState, frames: int, keys := 0) -> void:
	for n in frames:
		game.step(keys)

# --- Health bars ----------------------------------------------------------------

const BARS := """class First : NonSpell { hp = 300; time = 20s; void main() { wait(1000f); } }
class Second : SpellCard { name = 'Two'; hp = 100; time = 20s; void main() { wait(1000f); } }
class Usual : Boss { name = 'U'; bars = [[First, Second]]; }
class Ringed : Boss { name = 'R'; health_bar = HealthBar.AROUND; bar_style = BarStyle.NOTCHES; bars = [[First, Second]]; }
class Plain : Enemy { hp = 50; void main() { wait(1000f); } }
class Shown : Plain { health_bar = HealthBar.TOP; }
class Crate : Entity { hp = 80; solid_size = (60px, 20px); health_bar = HealthBar.ABOVE; }
class Block : Entity { health_bar = HealthBar.ABOVE; }
class Level : Stage { void main() { spawn(Usual); spawn(Ringed); spawn(Plain, at=Field.center); spawn(Shown, at=Field.center);
	spawn(Plain(health_bar=HealthBar.AROUND), at=Field.center);
	spawn(Crate, at=Field.center); spawn(Block, at=Field.center); wait(1000f); } }"""

func check_health_bars() -> void:
	var game := start("health bars", BARS)
	if game == null:
		return
	step(game, 100)
	var e := game.enemies
	var bars := []
	for i in GameBoard.MAX_ENEMIES:
		if e.is_used[i] and not e.is_stage[i]:
			bars.append(ECLNames.HealthBars.find_key(e.health_bar[i]))
	if bars != ["BAR_TOP", "BAR_AROUND", "BAR_HIDDEN", "BAR_TOP", "BAR_AROUND", "BAR_ABOVE", "BAR_ABOVE"]:
		fail("health bars: they are %s" % [bars])
	# What's drawn: the parts of a bar, the attack going on first
	var field := FieldRenderer.for_game(game, false)
	var boss := e.is_boss.find(1)
	if field.bar_sections(boss) != [[1.0, 0.25, 0], [0.25, 0.0, 1]]:
		fail("health bars: a full bar is %s" % [field.bar_sections(boss)])
	e.damage(boss, 100)
	if field.bar_sections(boss) != [[0.75, 0.25, 0], [0.25, 0.0, 1]]:
		fail("health bars: after 100 damage it's %s" % [field.bar_sections(boss)])
	if not field.has_health_bar(boss, ECLNames.HealthBars.BAR_TOP) or field.has_health_bar(boss, ECLNames.HealthBars.BAR_AROUND):
		fail("health bars: a boss's isn't at the top")
	# HP given back: the bar grows again
	e.hp[boss] += 50
	if field.bar_sections(boss) != [[0.875, 0.25, 0], [0.25, 0.0, 1]]:
		fail("health bars: with 50 HP given back it's %s" % [field.bar_sections(boss)])
	# An entity: a bar if it has HP, over the block it is
	var crate := e.health_bar.find(ECLNames.HealthBars.BAR_ABOVE)
	var block := e.health_bar.find(ECLNames.HealthBars.BAR_ABOVE, crate + 1)
	if not field.has_health_bar(crate, ECLNames.HealthBars.BAR_ABOVE) or field.has_health_bar(block, ECLNames.HealthBars.BAR_ABOVE):
		fail("health bars: an entity should have one only when it has HP")
	if field.half_size(crate) != Vector2(30, 16):
		fail("health bars: half the size of a block 60 x 20 with a radius of 16 is %s" % field.half_size(crate))
	e.damage(crate, 20)
	if field.bar_sections(crate) != [[0.75, 0.0, 0]]:
		fail("health bars: an entity's after 20 damage is %s" % [field.bar_sections(crate)])
	# With notches: one part, and a notch where the second attack starts
	var ringed := e.health_bar.find(ECLNames.HealthBars.BAR_AROUND)
	if field.drawn_sections(ringed) != [[1.0, 0.0, FieldRenderer.NOTCHED_BAR]] or field.bar_notches(ringed) != [0.25]:
		fail("health bars: with notches it's %s, %s" % [field.drawn_sections(ringed), field.bar_notches(ringed)])
	if field.drawn_sections(boss) != field.bar_sections(boss) or not field.bar_notches(boss).is_empty():
		fail("health bars: there are notches on a bar with colors")
	e.damage(ringed, 300)
	step(game, 2)
	if not field.bar_notches(ringed).is_empty():
		fail("health bars: the notch stays after its attack started: %s" % [field.bar_notches(ringed)])
	field.free()

# --- Teams ----------------------------------------------------------------------

# Sun has one more attack than Moon
const TEAM := """class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
class MoonOne : SpellCard { name = 'M1'; hp = 100; time = 20s; void main() { print("moon1"); Dot.fire_ring(20, 0deg, speed=0.1px); wait(1000f); } void on_end() { print("moon1 end"); } }
class MoonTwo : NonSpell { hp = 200; time = 30s; void main() { print("moon2"); Dot.fire_ring(20, 0deg, speed=0.1px); wait(1000f); } }
class Helper : Enemy { radius = 0px; void main() { print("helper", This.boss.hp); wait(2000f); } }
class SunOne : SpellCard { name = 'S1'; hp = 300; time = 25s; void main() { Sun me = find_nearest(Sun); print("sun1", count_enemies(Moon)); summon(Helper, at=This); Dot.fire_ring(20, 0deg, speed=0.1px); wait(1000f); } }
class SunTwo : SpellCard { name = 'S2'; hp = 400; time = 25s; void main() { print("sun2"); wait(2000f); } }
class SunThree : SpellCard { name = 'S3'; hp = 500; time = 25s; void main() { print("sun3"); Dot.fire_ring(20, 0deg, speed=0.1px); wait(2000f); } }
class Moon : Boss { name = 'Moon'; position = (100px, 100px); bars = [[MoonOne, MoonTwo]]; void on_start() { print("moon in"); wait(30f); } void on_defeat() { print("moon out"); } }
class Sun : Boss { name = 'Sun'; position = (280px, 100px); bars = [[SunOne], [SunTwo, SunThree]]; void on_start() { print("sun in"); } void on_defeat() { print("sun out"); } }
class Sisters : BossTeam { bosses = [Moon, Sun]; next_attack = NextAttack.%s; void on_start() { print("team in"); wait(50f); } void on_defeat() { print("team out"); } }
class Level : Stage { void main() { Sisters both = spawn(Sisters); wait_until(!both.is_alive); print("over"); wait(1000f); } }"""

const MOON := 0
const SUN := 1
var said := []   # what the scripts printed

# Plays, noting what's printed
func play(game: GameState, frames: int, keys := 0) -> void:
	for n in frames:
		game.step(keys)
		for line in game.enemies.prints:
			said.append(line)

# Plays until both attacks are going on (their main started)
func start_team(title: String, rule: String) -> GameState:
	said.clear()
	var game := start(title, TEAM % rule)
	if game != null:
		play(game, 180)
	return game

# Shoots a boss's attack down
func shoot_down(game: GameState, card: int) -> void:
	var e := game.enemies
	var boss := e.boss_with(card)
	if not e.can_be_shot(boss):
		fail("teams: boss %d can't be shot" % card)
	e.damage(boss, e.hp[boss] - e.next_attack_hp(boss))

# What's different from what should be, by name
func expect(title: String, found: Dictionary, wanted: Dictionary) -> void:
	for key in wanted:
		if found[key] != wanted[key]:
			fail("%s: %s is %s, not %s" % [title, key, found[key], wanted[key]])

func look(game: GameState) -> Dictionary:
	var e := game.enemies
	var moon := e.boss_with(MOON)
	var sun := e.boss_with(SUN)
	return { "cards": e.spell_name.slice(0, 2), "round": e.team_round, "bullets": game.bullets.is_used.count(1),
			"moon": "gone" if moon == -1 else ("waits" if e.is_waiting[moon] else "fights"),
			"sun": "gone" if sun == -1 else ("waits" if e.is_waiting[sun] else "fights"),
			"timers": [e.spell_timer[MOON] > 0, e.spell_timer[SUN] > 0], "names": Array(e.boss_name.slice(0, 2)) }

func check_all_down() -> void:
	var game := start_team("ALL_DOWN", "ALL_DOWN")
	if game == null:
		return
	var e := game.enemies
	var p := game.player
	expect("ALL_DOWN, first attacks", look(game), { "cards": PackedStringArray(["M1", "S1"]), "round": 1, "bullets": 40,
			"moon": "fights", "sun": "fights", "timers": [true, true], "names": ["Moon", "Sun"] })
	if e.spell_timer[SUN] - e.spell_timer[MOON] != 300 or e.boss_bars[MOON] != 0 or e.boss_bars[SUN] != 1:
		fail("ALL_DOWN: timers %s, bars left %s" % [e.spell_timer, e.boss_bars])
	# Moon is down: only her attack stops
	var before := p.score
	shoot_down(game, MOON)
	play(game, 5)
	var first_bonus := p.last_bonus
	expect("ALL_DOWN, Moon down", look(game), { "cards": PackedStringArray(["", "S1"]), "round": 1, "bullets": 40, "moon": "waits", "sun": "fights", "timers": [false, true] })
	var moon := e.boss_with(MOON)
	if p.bonus_timer == 0 or p.score < before + first_bonus or p.spell_failed[SUN]:
		fail("ALL_DOWN: Moon's bonus isn't given, or Sun's is lost")
	if e.is_hittable(moon) or e.enemy_at(e.x_pos[moon], e.y_pos[moon], 0) != -1:
		fail("ALL_DOWN: Moon can be shot, or hurts, while she waits")
	# A rollback in the middle gives the same frames
	var saved := game.snapshot()
	var hashes := [[], []]
	for turn in 2:
		game.restore(saved)
		for n in 200:
			if n == 60:
				shoot_down(game, SUN)
			game.step(0)
			hashes[turn].append(game.state_hash())
	if hashes[0] != hashes[1]:
		fail("ALL_DOWN: a rollback gives something else")
	game.restore(saved)
	play(game, 200)
	expect("ALL_DOWN, Moon waits", look(game), { "round": 1, "bullets": 40, "moon": "waits", "sun": "fights" })
	if not game.bullets.is_used.count(1) == 40:
		fail("ALL_DOWN: bullets were deleted")
	# Sun too: everything goes, the next attacks start
	before = p.score
	shoot_down(game, SUN)
	play(game, 5)
	expect("ALL_DOWN, both down", look(game), { "round": 2, "bullets": 0, "moon": "fights", "sun": "fights" })
	if p.score != before + p.last_bonus + 40 * PlayerRules.CANCEL_POINTS:
		fail("ALL_DOWN: both down gives %d points, not a bonus of %d and 40 bullets" % [p.score - before, p.last_bonus])
	play(game, 180)
	expect("ALL_DOWN, second attacks", look(game), { "cards": PackedStringArray(["", "S2"]), "bullets": 20, "timers": [true, true] })
	# Moon has no attack left: she leaves, Sun goes on
	shoot_down(game, SUN)
	play(game, 5)
	shoot_down(game, MOON)
	play(game, 200)
	expect("ALL_DOWN, Moon gone", look(game), { "cards": PackedStringArray(["", "S3"]), "round": 3, "moon": "gone", "sun": "fights", "bullets": 20 })
	shoot_down(game, SUN)
	play(game, 200)
	expect("ALL_DOWN, the end", look(game), { "moon": "gone", "sun": "gone", "bullets": 0 })
	var words := said.map(func(line): return str(line))
	var order := ["team in", "moon1", "moon1 end", "moon2", "sun3", "sun out", "team out", "over"]
	var at := -1
	for word in order:
		var next := -1
		for k in range(at + 1, words.size()):
			if words[k].contains(word):
				next = k
				break
		if next == -1:
			fail("ALL_DOWN: no \"%s\" in its place: %s" % [word, words])
			return
		at = next
	for word in ["moon in", "sun in", "moon out", "team in", "team out"]:
		if words.filter(func(w): return w.contains(word)).size() != 1:
			fail("ALL_DOWN: \"%s\" isn't there once: %s" % [word, words])

func check_one_down() -> void:
	var game := start_team("ONE_DOWN", "ONE_DOWN")
	if game == null:
		return
	var e := game.enemies
	var p := game.player
	var before := p.score
	shoot_down(game, MOON)
	play(game, 5)
	expect("ONE_DOWN, Moon down", look(game), { "cards": PackedStringArray(["", ""]), "round": 2, "bullets": 0, "moon": "fights", "sun": "fights" })
	if p.score != before + p.last_bonus + 40 * PlayerRules.CANCEL_POINTS:
		fail("ONE_DOWN: %d points, not Moon's bonus of %d and 40 bullets" % [p.score - before, p.last_bonus])
	if p.spell_failed[SUN]:
		fail("ONE_DOWN: Sun's card is shown as failed")
	play(game, 180)
	expect("ONE_DOWN, second attacks", look(game), { "cards": PackedStringArray(["", "S2"]), "timers": [true, true], "bullets": 20 })
	# Both in the same frame: no attack is skipped
	shoot_down(game, MOON)
	shoot_down(game, SUN)
	play(game, 200)
	expect("ONE_DOWN, third attacks", look(game), { "cards": PackedStringArray(["", "S3"]), "round": 3, "moon": "gone", "sun": "fights" })
	shoot_down(game, SUN)
	play(game, 200)
	if not str(said).contains("over"):
		fail("ONE_DOWN: the fight doesn't end: %s" % [said])

# A bomb or a hit loses the bonus of both cards
func check_bonus_lost() -> void:
	for is_bomb in [true, false]:
		var title := "teams, a bomb" if is_bomb else "teams, a hit"
		var game := start_team(title, "ALL_DOWN")
		if game == null:
			return
		var p := game.player
		p.never_hit = false
		p.invincible = 0
		p.infinite_lives = true
		if is_bomb:
			play(game, 2, PlayerState.IN_BOMB)
		else:
			game.bullets.spawn(Vector2i(p.x_pos, p.y_pos), 0, 0, game.enemies.bullet_cfg, 0, -1, 0)
			play(game, 12)
		if Array(p.spell_failed.slice(0, 2)) != [1, 1]:
			fail("%s: the cards lost are %s" % [title, p.spell_failed])
		p.never_hit = true
		var before := p.last_bonus
		p.bonus_timer = 0
		for card in [MOON, SUN]:
			game.enemies.end_attack(game.enemies.boss_with(card))
			play(game, 5)
		if p.bonus_timer != 0 or p.last_bonus != before:
			fail("%s: a bonus is given" % title)

# Out of time is down too, without a bonus
func check_time_out() -> void:
	var game := start_team("teams, out of time", "ALL_DOWN")
	if game == null:
		return
	var e := game.enemies
	e.spell_timer[MOON] = 3
	play(game, 10)
	expect("teams, Moon out of time", look(game), { "round": 1, "moon": "waits", "sun": "fights", "bullets": 40 })
	e.spell_timer[SUN] = 3
	play(game, 10)
	expect("teams, both out of time", look(game), { "round": 2, "bullets": 0 })
	if game.player.bonus_timer != 0:
		fail("teams: running out of time gives a bonus")

# One of them alone, in the same script: as a boss without a team
func check_alone() -> void:
	said.clear()
	var game := start("teams, alone", (TEAM % "ALL_DOWN").replace("Sisters both = spawn(Sisters)", "Moon both = spawn(Moon)"))
	if game == null:
		return
	play(game, 180)
	expect("teams, alone", look(game), { "round": 0, "moon": "fights", "sun": "gone", "bullets": 20 })
	shoot_down(game, MOON)
	play(game, 5)
	expect("teams, alone", look(game), { "round": 0, "moon": "fights", "bullets": 0 })
	play(game, 180)
	shoot_down(game, MOON)
	play(game, 200)
	if not str(said).contains("over"):
		fail("teams: a boss alone doesn't leave: %s" % [said])

func check_mistakes() -> void:
	var boss := "class One : NonSpell { } class B : Boss { bars = [[One]]; } class F : Enemy { } abstract class A : Boss { } "
	for case in [["class T : BossTeam { }", "a team needs its bosses"], ["class T : BossTeam { bosses = [B]; }", "a team has 2 or 3 bosses"],
			["class T : BossTeam { bosses = [B, B, B, B]; }", "a team has 2 or 3 bosses"], ["class T : BossTeam { bosses = [B, F]; }", "extend Boss"],
			["class T : BossTeam { bosses = [B, A]; }", "A is abstract"], ["class T : BossTeam { bosses = [B, B]; next_attack = 3; }", "next_attack"],
			["class T : BossTeam { bosses = [B, B]; void main() { } }", "BossTeam has no method main"],
			["class S : Stage { void main() { spawn(T); } } class T : BossTeam { bosses = [B, B, B]; }", ""]]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("team", boss + case[0])
		var found := " / ".join(compiler.errors)
		if (case[1] == "") != (found == "") or (case[1] != "" and not found.contains(case[1])):
			fail("teams: %s says: %s" % [case[0], found])

# --- Shared attacks (TeamCard) ----------------------------------------------------

# Both: the shared attack, of any type
const SHARED := """class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
class MoonOne : NonSpell { hp = 100; time = 90s; void main() { wait(9000f); } }
class SunOne : NonSpell { hp = 100; time = 90s; void main() { wait(9000f); } }
class Both : %s, TeamCard { %s void main() { print("both", This.x / 1px, This.y / 1px, This.hp); start(This.rain()); This.bosses[0].move_to((60px, 140px), 30f); This.bosses[1].anger += 5; wait(40f); print("moved", This.x / 1px, This.y / 1px); wait(9000f); }
	void rain() { Dot.fire_ring(10, 0deg, speed=0.1px); Dot.fire_ring(10, 0deg, speed=0.1px, at=This.bosses[1]); wait(9000f); } void on_end() { print("both end"); wait(40f); print("ended"); } }
class Moon : Boss { name = 'Moon'; position = (100px, 100px); bars = [[MoonOne], [Both], [MoonOne]]; }
class Sun : Boss { name = 'Sun'; int anger = 1; position = (280px, 100px); bars = [[SunOne], [Both], [SunOne]]; void on_defeat() { print("anger", This.anger); } }
class Sisters : BossTeam { bosses = [Moon, Sun]; next_attack = NextAttack.%s; }
class Level : Stage { void main() { Sisters both = spawn(Sisters); wait_until(!both.is_alive); print("over"); wait(1000f); } }"""

# What the scripts printed, without the lines
func texts() -> Array:
	return said.map(func(p): return p[1])

# Plays until the shared attack is going on
func start_shared(title: String, kind: String, settings := "", rule := "ONE_DOWN") -> GameState:
	said.clear()
	if kind != "NonSpell":
		settings += " name = 'Both';"
	if kind != "TimeoutCard":
		settings += " hp = 500;"
	var game := start(title, SHARED % [kind, settings, rule])
	if game == null:
		return null
	play(game, 120)
	shoot_down(game, MOON)
	if rule == "ALL_DOWN":
		shoot_down(game, SUN)
	play(game, 180)
	if not "both 190 100 %d" % (1000 if kind == "TimeoutCard" else 500) in texts():
		fail("%s: it doesn't start between them: %s" % [title, said])
	if not "moved 170 120" in texts():
		fail("%s: This doesn't follow the bosses: %s" % [title, said])
	return game

func check_shared(kind: String) -> void:
	var title := "TeamCard, a " + kind
	var game := start_shared(title, kind, "time = 20s;" if not kind in StgLibrary.UNTIMED else "", "ALL_DOWN" if kind == "SpellCard" else "ONE_DOWN")
	if game == null:
		return
	var e := game.enemies
	var is_card := kind != "NonSpell"
	expect(title, look(game), { "cards": PackedStringArray(["Both" if is_card else "", ""]), "round": 2, "bullets": 20, "moon": "fights", "sun": "fights",
			"timers": [not kind in StgLibrary.UNTIMED, false] })
	var moon := e.boss_with(MOON)
	var sun := e.boss_with(SUN)
	var field := FieldRenderer.for_game(game, false)
	var can_shoot := kind != "TimeoutCard"
	if field.count_top_bars() != int(can_shoot):
		fail("%s: %d bars at the top" % [title, field.count_top_bars()])
	for boss in [moon, sun]:
		if e.can_be_shot(boss) != can_shoot:
			fail("%s: boss %d can be shot: %s" % [title, boss, e.can_be_shot(boss)])
		e.damage(boss, 50)
	game.rules.damage_around(100, 100, 0)   # a bomb: only once for both
	play(game, 1)
	var left := 300 if can_shoot else 1000
	if e.hp[moon] != left or e.hp[sun] != left:
		fail("%s: after shooting both they have %d and %d, not %d" % [title, e.hp[moon], e.hp[sun], left])
	if can_shoot and field.bar_sections(moon) != field.bar_sections(sun) or can_shoot and field.bar_sections(sun)[0][0] != 0.6:
		fail("%s: their bars are %s and %s" % [title, field.bar_sections(moon), field.bar_sections(sun)])
	field.free()
	# A snapshot in the middle of it
	var before := game.snapshot()
	play(game, 30)
	var hash_after := game.state_hash()
	game.restore(before)
	play(game, 30)
	if game.state_hash() != hash_after:
		fail("%s: it isn't the same after a rollback" % title)
	var score := game.player.score
	if can_shoot:
		e.damage(sun, 1000)
		play(game, 3)
	else:
		play(game, e.spell_timer[0] + 3)
	expect(title + ", over", look(game), { "cards": PackedStringArray(["", ""]), "bullets": 0, "timers": [false, false] })
	var points := game.player.score - score
	if (points > 0) != is_card or points > PlayerRules.capture_bonus(1200, 1200, ECLNames.CardTypes.REGULAR) + 10000:
		fail("%s: it gives %d points" % [title, points])
	play(game, 180)
	if texts().count("both end") != 1 or texts().count("ended") != 1:
		fail("%s: on_end: %s" % [title, said])
	expect(title + ", the next ones", look(game), { "round": 3, "moon": "fights", "sun": "fights", "names": ["Moon", "Sun"] })
	if e.is_sharing.has(1) or e.find_enemy(e.team_host) != -1:
		fail("%s: it's still there" % title)
	shoot_down(game, MOON)
	shoot_down(game, SUN)
	play(game, 260)
	if not "anger 6" in texts() or not "over" in texts():
		fail("%s: the fight doesn't end: %s" % [title, said])

func check_shared_time_out() -> void:
	var game := start_shared("TeamCard, out of time", "SpellCard", "time = 6s;")
	if game == null:
		return
	var score := game.player.score
	play(game, 320)
	if game.player.score != score or texts().count("both end") != 1:
		fail("TeamCard, out of time: %d points, %s" % [game.player.score - score, said])

func check_last_word_hit() -> void:
	var game := start_shared("TeamCard, a hit", "LastWord")
	if game == null:
		return
	var lives := game.player.lives
	game.player.never_hit = false
	game.bullets.x_pos[game.bullets.is_used.find(1)] = game.player.x_pos
	game.bullets.y_pos[game.bullets.is_used.find(1)] = game.player.y_pos
	play(game, 30)
	expect("TeamCard, a hit", look(game), { "cards": PackedStringArray(["", ""]), "bullets": 0 })
	if game.player.lives != lives or texts().count("both end") != 1:
		fail("TeamCard, a hit: %d lives of %d, %s" % [game.player.lives, lives, said])

# A boss leaves in the middle of it, then the other one
func check_shared_left() -> void:
	var game := start_shared("TeamCard, one leaves", "SpellCard", "time = 20s;")
	if game == null:
		return
	var e := game.enemies
	e.delete_enemy(e.boss_with(MOON))
	play(game, 2)
	var host := e.find_enemy(e.team_host)
	var sun := e.boss_with(SUN)
	if host == -1 or e.x_pos[host] != e.x_pos[sun] or e.spell_active[0] == 0:
		fail("TeamCard, one leaves: the card doesn't go on with the other")
	e.delete_enemy(sun)
	play(game, 60)
	if e.find_enemy(e.team_host) != -1 or e.spell_active[0] == 1 or not "over" in texts():
		fail("TeamCard: it stays without its bosses: %s" % [said])

# This.bosses in the bosses' own attacks and in the team
const BOSSES := """class One : NonSpell { hp = 100; time = 90s; void main() { Moon moon = This.bosses[0]; print("one", moon.is_alive, moon.anger, This.bosses[1].is_alive); This.bosses[0].start(shout(7)); wait(9000f); } }
class Two : NonSpell { hp = 100; time = 90s; void main() { print("two", This.bosses[0].anger, This.bosses[1].x / 1px); wait(9000f); } }
class Moon : Boss { int anger = 3; position = (100px, 100px); bars = [[One]]; void shout(int n) { print("shout", n); } }
class Sun : Boss { position = (280px, 100px); bars = [[Two]]; }
class Sisters : BossTeam { bosses = [Moon, Sun]; void on_start() { This.bosses[0].anger = 4; } }
class Level : Stage { void main() { spawn(%s); wait(9000f); } }"""

func check_bosses() -> void:
	for case in [["Sisters", ["one 1 4 1", "shout 7", "two 4 280"]], ["Moon", ["one 1 3 0", "shout 7"]], ["Sun", ["two 0 280"]]]:
		said.clear()
		var game := start("This.bosses", BOSSES % case[0])
		if game == null:
			return
		play(game, 150)
		var found := texts()
		found.sort()
		if found != case[1]:
			fail("This.bosses, %s: %s" % [case[0], said])

func check_shared_mistakes() -> void:
	var team := "class T : BossTeam { bosses = [A, B]; } "
	var both := "class E : SpellCard, TeamCard { name = 'E'; void main() { %s } } class N : NonSpell { } "
	var pair := "class A : Boss { bars = [[N], [E]]; } class B : Boss { bars = [[N], [E]]; } "
	for case in [
			[both % "" + pair + team, ""],
			["class E : TeamCard { } ", "say which type of attack it is too"],
			["class E : Enemy, TeamCard { } ", "TeamCard is for the attacks of a boss"],
			["interface TeamCard { void a(); } class F : Enemy { }", "built-in name"],
			[both % "" + "class A : Boss { bars = [[N], [E]]; } class B : Boss { bars = [[N]]; } " + team, "A has E, but B doesn't"],
			[both % "" + "class A : Boss { bars = [[N], [E]]; } class B : Boss { bars = [[E], [N]]; } " + team, "attack number 2 of A, and number 1 of B"],
			[both % "" + "class A : Boss { bars = [[N, E]]; } class B : Boss { bars = [[N, E]]; } " + team, "E needs a health bar to itself"],
			[both % "" + pair + team + "class S : Stage { void main() { spawn(A); } }", "can't be fought alone"],
			[both % "" + pair + team + "class S : Stage { void main() { spawn(E); } }", "E is a TeamCard"],
			[both % "" + "class A : Boss { bars = [[N], [E]]; } ", "it needs a team"],
			[both % "" + "class S : Stage { void main() { } }", "in no boss's bars"],
			[both % "move_to(Field.center, 60f);" + pair + team, "This.bosses[0].move_to"],
			[both % "print(This.boss.x);" + pair + team, "say which one, like This.bosses[0]"],
			[both % "print(This.bosses[2].x);" + pair + team, "T has 2 bosses: This.bosses[0] to This.bosses[1]"],
			[both % "int i = 0; print(This.bosses[i].x);" + pair + team, "the number of This.bosses is written there"],
			[both % "print(This.bosses);" + pair + team, "one boss at a time"],
			[both % "print(This.bosses[0].nope);" + pair + team, "no .nope"],
			[both % "B b = This.bosses[0];" + pair + team, "b"],
			["class E : SpellCard, TeamCard { name = 'E'; position = Field.center; } class N : NonSpell { } " + pair + team, "a TeamCard has no position"],
			["class F : Enemy { void main() { print(This.bosses[0].x); } }", "This.bosses is for a BossTeam"],
			["class F : Enemy { int bosses = 0; }", "bosses is a built-in name"],
			["class N : NonSpell { void main() { print(This.bosses[0].x); } } class A : Boss { bars = [[N]]; }", "A is in no team"]]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("team", case[0])
		var found := " / ".join(compiler.errors)
		if (case[1] == "") != (found == "") or (case[1] != "" and not found.contains(case[1])):
			fail("TeamCard: %s says: %s" % [case[0], found])

# --- Phases (FinalCard, on_phase) -------------------------------------------------

const FINAL := """class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
class Helper : Enemy { radius = 0px; void main() { wait(9000f); } }
class Finale : FinalCard%s { name = 'Finale'; hp = 900;
	void main() {
		on_phase(66%%) { print("two", This.hp); Dot.fire_ring(7, 0deg, speed=0.1px); forever { wait(1f); print("tick two"); } }
		on_phase(300) { print("three", This.hp); wait(9000f); }
		print("one", This.hp); summon(Helper, at=(100px, 100px)); Dot.fire_ring(20, 0deg, speed=0.1px); Dot.fire_laser(90deg, 0.1px, 60px, 8px); wait(9000f); }
	void on_end() { print("end"); } }
"""
const ALONE := """class Chief : Boss { name = 'Chief'; bars = [[Finale]]; }
class Level : Stage { void main() { spawn(Chief); wait(9000f); } }"""

# Plays until the first phase is going on
func start_final(title: String) -> GameState:
	said.clear()
	var game := start(title, FINAL % "" + ALONE)
	if game != null:
		play(game, 130)
	return game

func check_phases() -> void:
	var game := start_final("phases")
	if game == null:
		return
	var e := game.enemies
	var boss := e.is_boss.find(1)
	var field := FieldRenderer.for_game(game, false)
	if texts() != ["one 900"] or game.bullets.is_used.count(1) != 20 or game.lasers.is_used.count(1) != 1:
		fail("phases: the first one: %s" % [said])
	if field.bar_sections(boss).size() != 3 or field.bar_sections(boss)[0][2] != 1 or field.bar_sections(boss)[2][2] != 3:
		fail("phases: the bar is %s" % [field.bar_sections(boss)])
	# Time alone changes nothing, and there's no timer
	play(game, 3000)
	if texts() != ["one 900"] or e.spell_timer[0] != 0 or e.spell_active[0] == 0:
		fail("phases: time alone changes something: %s" % [said])
	var score := game.player.score
	e.damage(boss, 306)
	play(game, 2)
	var helpers := e.is_used.count(1)   # the stage and the boss
	if game.bullets.is_used.count(1) != 0 or game.lasers.is_used.count(1) != 0 or helpers != 2 or e.spell_active[0] == 0:
		fail("phases: at the notch: %d bullets, %d lasers, %d enemies" % [game.bullets.is_used.count(1), game.lasers.is_used.count(1), helpers])
	if not game.items.is_used.count(1) == 0 or game.player.score != score:
		fail("phases: a notch gives items or points")
	# The boss can't be hurt until the next pattern starts, and its bar stays there
	e.damage(boss, 100)
	if e.hp[boss] != 594 or not field.has_health_bar(boss, ECLNames.HealthBars.BAR_TOP) or field.bar_sections(boss)[0][2] != 2:
		fail("phases: during the pause it has %d HP, its bar is %s" % [e.hp[boss], field.bar_sections(boss)])
	var before := game.snapshot()
	play(game, 80)
	var after := game.state_hash()
	game.restore(before)
	said.clear()
	play(game, 80)
	if game.state_hash() != after:
		fail("phases: it isn't the same after a rollback")
	if texts()[0] != "two 594" or game.bullets.is_used.count(1) != 7:
		fail("phases: the second one: %s" % [said])
	e.damage(boss, 100)
	if e.hp[boss] != 494:
		fail("phases: the second one can't be shot")
	# The last notch, then its end
	e.damage(boss, 194)
	play(game, 70)
	said.clear()
	play(game, 10)
	if not said.is_empty() or e.hp[boss] != 300 or field.bar_sections(boss) != [[1.0 / 3.0, 0.0, 3]]:
		fail("phases: the third one: %s, %d HP, %s" % [said, e.hp[boss], field.bar_sections(boss)])
	field.free()
	e.damage(boss, 300)
	play(game, 40)
	if texts() != ["end"] or game.player.last_bonus != PlayerRules.FIXED_BONUS:
		fail("phases: its end: %s, a bonus of %d" % [said, game.player.last_bonus])

# One hit worth the whole card only takes it to its next phase; a script can still end it
func check_phase_strong_hit() -> void:
	var game := start_final("phases, a strong hit")
	if game == null:
		return
	var e := game.enemies
	var boss := e.is_boss.find(1)
	for left in [594, 300, 0]:
		e.damage(boss, 5000)
		e.damage(boss, 5000)
		if left > 0 and e.hp[boss] != left:
			fail("phases, a strong hit: %d HP, not %d" % [e.hp[boss], left])
		play(game, 80)
	if e.spell_active[0] == 1 or texts().count("end") != 1:
		fail("phases, a strong hit: it doesn't end: %s" % [said])
	game = start_final("phases, ended by the script")
	game.enemies.end_attack(game.enemies.is_boss.find(1))
	play(game, 40)
	if texts() != ["one 900", "end"]:
		fail("phases, ended by the script: %s" % [said])

# A hit costs a life and the bonus, and the card goes on to its last phase
func check_phases_hit() -> void:
	var game := start_final("phases, a hit")
	if game == null:
		return
	var p := game.player
	var e := game.enemies
	var lives := p.lives
	p.never_hit = false
	p.invincible = 0
	game.bullets.spawn(Vector2i(p.x_pos, p.y_pos), 0, 0, BulletManager.DEFAULT_CFG, 0)
	play(game, 200)
	if p.lives != lives - 1 or e.spell_active[0] == 0:
		fail("phases, a hit: %d lives of %d, the card is there: %d" % [p.lives, lives, e.spell_active[0]])
	for n in 3:
		e.damage(e.is_boss.find(1), 5000)
		play(game, 80)
	if e.spell_active[0] == 1 or p.last_bonus != 0:
		fail("phases, a hit: a bonus of %d" % p.last_bonus)

# The card of a whole team: both bosses go to the next phase
func check_shared_phases() -> void:
	said.clear()
	var game := start("shared phases", FINAL % ", TeamCard" + """class Moon : Boss { name = 'Moon'; position = (100px, 100px); bars = [[Finale]]; }
class Sun : Boss { name = 'Sun'; position = (280px, 100px); bars = [[Finale]]; }
class Sisters : BossTeam { bosses = [Moon, Sun]; }
class Level : Stage { void main() { spawn(Sisters); wait(9000f); } }""")
	if game == null:
		return
	play(game, 180)
	var e := game.enemies
	for k in 3:
		e.damage(e.boss_with(k % 2), 5000)
		play(game, 100)
	var found := texts().filter(func(t): return t != "tick two")
	if found != ["one 900", "two 594", "three 300", "end"]:
		fail("shared phases: %s" % [found])

func check_phase_mistakes() -> void:
	var card := "class F : FinalCard { name = 'F'; %s void main() { %s } } class N : NonSpell { } "
	var phase := "on_phase(%d%%) { } "
	for case in [
			[card % ["", ""], ""],
			[card % ["", phase % 80 + phase % 60 + phase % 40 + phase % 20], ""],
			[card % ["", phase % 80 + phase % 60 + phase % 40 + phase % 20 + phase % 10], "5 phases at most"],
			[card % ["time = 60s;", ""], "a final card has no time"],
			[card % ["", "on_time_left(5s) { }"], "that have a time"],
			[card % ["", ""] + "class B : Boss { bars = [[N, F]]; }", "F needs a health bar to itself"],
			[card % ["", ""] + "class B : Boss { bars = [[N], [F]]; }", ""],
			["class C : SpellCard { name = 'C'; void main() { on_phase(50%) { } } }", "on_phase is for a FinalCard"],
			["class E : Enemy { void main() { on_phase(50%) { } } }", "on_phase is for a FinalCard"],
			["class P : Pattern { void main() { on_phase(50%) { } } }", "on_phase is for a FinalCard"]]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("phases", case[0])
		var found := " / ".join(compiler.errors)
		if (case[1] == "") != (found == "") or (case[1] != "" and not found.contains(case[1])):
			fail("phases: %s says: %s" % [case[0], found])
