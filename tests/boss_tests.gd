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
class Ringed : Boss { name = 'R'; health_bar = HealthBar.AROUND; bars = [[First, Second]]; }
class Plain : Enemy { hp = 50; void main() { wait(1000f); } }
class Shown : Plain { health_bar = HealthBar.TOP; }
class Level : Stage { void main() { spawn(Usual); spawn(Ringed); spawn(Plain, at=Field.center); spawn(Shown, at=Field.center);
	spawn(Plain(health_bar=HealthBar.AROUND), at=Field.center); wait(1000f); } }"""

func check_health_bars() -> void:
	var game := start("health bars", BARS)
	if game == null:
		return
	step(game, 100)
	var e := game.enemies
	var bars := []
	for i in GameBoard.MAX_ENEMIES:
		if e.is_used[i] and not e.is_stage[i]:
			bars.append(ECLParser.HealthBars.find_key(e.health_bar[i]))
	if bars != ["BAR_TOP", "BAR_AROUND", "BAR_HIDDEN", "BAR_TOP", "BAR_AROUND"]:
		fail("health bars: they are %s" % [bars])
	# What's drawn: the parts of a bar, the attack going on first
	var field := FieldRenderer.for_game(game, false)
	var boss := e.is_boss.find(1)
	if field.bar_sections(boss) != [[1.0, 0.25, 0], [0.25, 0.0, 1]]:
		fail("health bars: a full bar is %s" % [field.bar_sections(boss)])
	e.damage(boss, 100)
	if field.bar_sections(boss) != [[0.75, 0.25, 0], [0.25, 0.0, 1]]:
		fail("health bars: after 100 damage it's %s" % [field.bar_sections(boss)])
	if not field.has_health_bar(boss, ECLParser.HealthBars.BAR_TOP) or field.has_health_bar(boss, ECLParser.HealthBars.BAR_AROUND):
		fail("health bars: a boss's isn't at the top")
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
