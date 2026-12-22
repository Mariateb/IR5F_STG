extends RefCounted

# ---------------------------------------------------------------------------
# Health bars, and fights with several bosses: played without a window, by a
# player who doesn't move. Run by the stg tests.
# ---------------------------------------------------------------------------

var problems := PackedStringArray()

# Plays everything; the problems it found, none if it's all right
func run() -> PackedStringArray:
	check_health_bars()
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
