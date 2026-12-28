extends "res://tests/plane_tests.gd"
# The stage's title (show_title): how long it's there, what a script can say,
# and what's drawn.

const FADE := EnemyState.TITLE_FADE

func test_title(_cards: PackedStringArray) -> void:
	group = "title"
	check_time()
	check_inherited()
	check_skipped()
	check_title_rollback()
	check_title_mistakes()
	check_title_drawn()

const TITLED := """
	label = "Stage 2";
	title = "Misty | \\"Lake\\"";
	subtitle = "In the mist";
	void main() { wait(5f); show_title(time=40f); wait(400f); }"""

func check_time() -> void:
	var game := stage_of(TITLED)
	if game == null:
		return
	var e := game.enemies
	expect("not yet", e.title_time, 0)
	play(game, 10)
	expect("its lines", [e.title_lines, e.title_time], [PackedStringArray(["Stage 2", "Misty | \"Lake\"", "In the mist"]), 40])
	var count := e.title_age
	while e.title_time > 0 and count < 1000:
		game.step(0)
		count += 1
	expect("how long it's there", count, 40 + 2 * FADE)
	game = stage_of("""void main() { wait(400f); } }
	class First : Stage { title = "A"; void main() { show_title(); wait(100f); show_title(time=1f); wait(50f); go_to(S); }""")
	if game == null:
		return
	play(game, 60)
	expect("its usual time, nothing around it", [game.enemies.title_time, game.enemies.title_lines], [180, PackedStringArray(["", "A", ""])])
	play(game, 60)
	expect("again, from the start", [game.enemies.title_time, game.enemies.title_age < 25], [1, true])
	play(game, 60)
	expect("gone with the stage", [game.enemies.title_time, game.enemies.title_lines[1]], [0, ""])

func check_inherited() -> void:
	var game := stage_of("""void main() { wait(1f); } }
	class Base : Stage { title = "Base"; label = "One"; void main() { This.begin(); wait(90f); } void begin() { show_title(time=9f); } }
	class Child : Base { title = "Child";""")
	if game == null:
		return
	play(game, 5)
	expect("a stage that extends another", [game.enemies.title_lines, game.enemies.title_time], [PackedStringArray(["One", "Child", ""]), 9])

func check_skipped() -> void:
	var game := stage_of("""title = "A"; void main() { show_title(); wait(10f); section("later"); wait(400f); }""")
	if game == null:
		return
	expect("the section is reached", game.skip_to("later"), true)
	play(game, 5)
	expect("not shown past it", game.enemies.title_time, 0)

func check_title_rollback() -> void:
	var game := stage_of(TITLED)
	if game == null:
		return
	play(game, 30)
	var saved := game.snapshot()
	var age := game.enemies.title_age
	var hashes := []
	for k in 100:
		game.step(0)
		hashes.append(game.state_hash())
	game.restore(saved)
	expect("back to where it was", [game.enemies.title_age, game.enemies.title_time], [age, 40])
	for k in 100:
		game.step(0)
		if game.state_hash() != hashes[k]:
			fail("title: another state after a rollback, %d frames later" % (k + 1))
			return

func check_title_mistakes() -> void:
	for case in [
		["class S : Stage { void main() { show_title(); wait(1f); } }", "needs the stage's title"],
		["class E : Enemy { void main() { show_title(); } } class S : Stage { title = \"A\"; void main() { spawn(E, at=(0px, 0px)); wait(1f); } }", "is for a stage"],
		["class S : Stage { title = 5; void main() { show_title(); wait(1f); } }", "title"],
	]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("title", case[0])
		if compiler.errors.is_empty() or not "\n".join(compiler.errors).contains(case[1]):
			fail("title: '%s' should say '%s', says %s" % [case[0], case[1], compiler.errors])

func check_title_drawn() -> void:
	var game := stage_of(TITLED)
	if game == null:
		return
	var screen := GameScreen.new(game, FieldRenderer.for_game(game))
	runner.root.add_child(screen)
	var e := game.enemies
	expect("nothing", screen.title_shown(), 0.0)
	e.title_time = 40
	var seen := []
	for age in [0, FADE / 2, FADE, FADE + 40, FADE + 40 + FADE / 2]:
		e.title_age = age
		seen.append(screen.title_shown())
	expect("it comes, stays and goes", seen, [0.0, 0.5, 1.0, 1.0, 0.5])
	var font := UiFont.dialogue_font()
	expect("its own size", GameScreen.title_size(font, "Misty Lake", 36), 36)
	var long := "A very long title for a stage that goes on and on"
	var size := GameScreen.title_size(font, long, 36)
	expect("a long one fits", [size < 36, font.get_string_size(long, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= ScreenLayout.FIELD_SIZE.x - 2 * GameScreen.TITLE_MARGIN], [true, true])
	screen.free()
