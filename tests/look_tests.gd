extends "res://tests/test_group.gd"
# What's drawn to look good (RenderSettings.set_effects): which picture an enemy
# shows, where the effects start, and that none of it changes the game. No test
# can say if it looks right.

const LOOKS := """{ "looks": {
	"WALKER": { "image": "res://tests/art/blade.png", "frame": [32, 32], "frame_time": 4, "idle": [0, 3], "move": [3, 4], "attack": [7, 3], "scale": 1 },
	"STILL": { "image": "res://tests/art/blade.png", "frame": [32, 32], "idle": [2, 1] } },
	"portraits": { "PLACEHOLDER_RED": { "color": "#c8505a" } } }"""

func test_look(_cards: PackedStringArray) -> void:
	for code: String in [BackgroundEffects.COMBINE_SHADER, LaserGlow.BLUR]:
		var shader := Shader.new()
		shader.code = code
		expect("a shader that can't be read", shader.get_shader_uniform_list().is_empty(), false)
	check_mistakes()
	AssetList.load_text(LOOKS)
	check_animation()
	check_attack()
	await check_effects()
	AssetList._static_init()
	RenderSettings.shared.set_effects(RenderSettings.Effects.ALL)
	await check_game()

func expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		fail("look: %s: %s, not %s" % [what, got, wanted])

# A game from the text of a card
func game_of(code: String) -> GameState:
	var path := "user://look_%d.ir5f" % hash(code)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(code)
	file.close()
	var game: GameState = Scenario.create(path)
	DirAccess.remove_absolute(path)
	if game == null:
		fail("look: a test card doesn't compile")
	return game

# What assets.json can't say
func check_mistakes() -> void:
	Engine.print_error_messages = false
	var sheet := '"image": "res://tests/art/blade.png", '
	for look: String in [sheet + '"frame": [32, 32]', sheet + '"idle": [0, 2]', sheet + '"frame": [32], "idle": [0, 2]', sheet + '"frame": [32, 64], "idle": [0, 1]',
			sheet + '"frame": [32, 32], "idle": [8, 3]', sheet + '"frame": [32, 32], "idle": [0, 3], "move": [0, 11]', sheet + '"frame": [32, 32], "idle": [0, 0]',
			sheet + '"frame": [32, 32], "idle": [0.5, 2]', sheet + '"frame": [32, 32], "idle": [0, 2], "frame_time": 0', sheet + '"frame": 32, "idle": [0, 2]',
			sheet + '"frame": [32, 32], "idle": ["a", 2]', '"color": "#ffffff", "frame": [32, 32], "idle": [0, 1]']:
		if AssetList.load_text('{ "looks": { "BAD": { %s } } }' % look):
			fail("look: accepted %s" % look)
	Engine.print_error_messages = true

# Idle, then right, then left, then still: the picture shown, and its side
func check_animation() -> void:
	var game := game_of("""class W : Enemy { hp = 100; look = Look.WALKER; void main() {
		wait(20f); move_to(This + (100px, 0px), 40f); wait(20f); move_to(This + (-100px, 0px), 40f); wait(60f); } }
		class C : SpellCard { name = 'C'; void main() { summon(W, at=(150px, 100px)); wait(300f); } }""")
	if game == null:
		return
	var animation := EnemyAnimation.new(game.enemies)
	var seen := []
	for n in 150:
		game.play()
		var slots := PackedInt32Array()
		var i := game.enemies.sprite.find(AssetList.looks.WALKER)
		if i == -1:
			continue
		slots.append(i)
		animation.update(slots, 1)
		var now := [animation.playing[i], int(animation.region(i).position.x) / 32, animation.is_flipped(i)]
		if seen.is_empty() or seen[-1] != now:
			seen.append(now)
	var idle := EnemyAnimation.Playing.IDLE
	var move := EnemyAnimation.Playing.MOVE
	var walks := seen.filter(func(s): return s[0] == move)
	expect("walking", walks, [[move, 3, false], [move, 4, false], [move, 5, false], [move, 6, false], [move, 3, true], [move, 4, true], [move, 5, true], [move, 6, true]])
	expect("standing", seen.filter(func(s): return s[0] == idle and (s[1] > 2 or s[2])), [])
	expect("the first ones", seen.slice(0, 4), [[idle, 0, false], [idle, 1, false], [idle, 2, false], [idle, 0, false]])
	expect("a look that isn't animated", EnemyAnimation.first_region(AssetList.looks.STILL), Rect2(64, 0, 32, 32))

# A boss that starts a card: its attack once, then idle again. Stopped, it stays as it is
func check_attack() -> void:
	var game := game_of("class C : SpellCard { name = 'C'; void main() { wait(300f); } }")
	if game == null:
		return
	var animation := EnemyAnimation.new(game.enemies)
	var boss := 0
	game.enemies.sprite[boss] = AssetList.looks.WALKER
	var pictures := []
	for n in 40:
		game.play()
		animation.update(PackedInt32Array([boss]), 1)
		var picture := int(animation.region(boss).position.x) / 32
		if pictures.is_empty() or pictures[-1] != picture:
			pictures.append(picture)
	var from := pictures.find(7)
	expect("the attack", pictures.slice(from, from + 5) if from != -1 else pictures, [7, 8, 9, 0, 1])
	expect("only once", pictures.count(7), 1)
	var before := animation.region(boss)
	for n in 20:
		animation.update(PackedInt32Array([boss]), 0)
	expect("stopped", animation.region(boss), before)

# Where the effects start, and that each amount of them has the right ones
func check_effects() -> void:
	var game := game_of("""class B : Bullet { shape = Shape.RICE; color = Color.RED; void on_burst() { B.fire_ring(5, 0deg, speed=1px); } }
		class C : SpellCard { name = 'C'; void main() { wait(5f); B.fire_ring(60, 0deg, speed=2px); B.fire_ring(60, 9deg, speed=1px);
			B.fire(0deg, 1px, at=(50px, 50px)); wait(200f); } }""")
	if game == null:
		return
	var field := FieldRenderer.for_game(game)
	runner.root.add_child(field)
	var settings := RenderSettings.shared
	settings.set_effects(RenderSettings.Effects.ALL)
	var most := 0
	var texts := 0
	for n in 100:
		game.play()
		field.refresh()
		most = maxi(most, field.effects.p_pos.size())
		texts = maxi(texts, field.boss_effects.text_age[0])
		if n % 10 == 0:
			await runner.process_frame
	expect("a puff for each place", most, 2)
	expect("a circle behind the boss", [field.boss_effects.shown.size(), field.boss_effects.shown[0].radius > 90.0, field.scenery.effects.ripples.size()], [1, true, 1])
	expect("the text", texts > 30, true)
	expect("no light without a laser", field.laser_glow.visible, false)
	game.enemies.lasers.is_used[0] = 1
	field.refresh()
	expect("a light with one", [field.laser_glow.visible, field.laser_glow.small.render_target_update_mode], [true, SubViewport.UPDATE_ALWAYS])
	settings.set_effects(RenderSettings.Effects.FEW)
	field.refresh()
	expect("fewer", [field.laser_glow.visible, field.laser_glow.small.render_target_update_mode, field.scenery.effects.ripples.size(), settings.fired_puffs, settings.boss_circle, settings.name_ribbon],
			[false, SubViewport.UPDATE_DISABLED, 0, false, true, true])
	settings.set_effects(RenderSettings.Effects.NONE)
	expect("none", [settings.boss_circle, settings.card_text, settings.name_ribbon, settings.boss_ripples, settings.player_trail], [false, false, false, false, false])
	settings.set_effects(RenderSettings.Effects.ALL)
	# The boss leaves: its circle too
	game.enemies.is_used[0] = 0
	for n in 40:
		field.boss_effects.update()
	expect("no boss, no circle", field.boss_effects.shown.size(), 0)
	# The trail: off unless it's asked for, only at a certain speed
	expect("no trail", field.trail.size(), 0)
	settings.player_trail = true
	for n in 20:
		game.play()
		field.refresh()
	expect("a trail", field.trail.size(), FieldRenderer.TRAIL_FRAMES + 1)
	await runner.process_frame
	field.queue_free()

# A stage drawn with everything, with nothing, and not at all: the same game
func check_game() -> void:
	for stage: String in ["pillar_hall.ir5f", "the_machine.ir5f"]:
		var path := stages_dir + "/" + stage
		if not FileAccess.file_exists(path):
			continue
		var games: Array[GameState] = []
		var fields: Array[FieldRenderer] = []
		for k in 3:
			games.append(Scenario.create_stage(path))
			if k < 2:
				fields.append(FieldRenderer.for_game(games[k]))
				runner.root.add_child(fields[k])
		for n in frames(1200):
			for k in 3:
				games[k].play_player()
				if k < 2:
					RenderSettings.shared.set_effects(RenderSettings.Effects.ALL if k == 0 else RenderSettings.Effects.NONE)
					fields[k].refresh()
			if n % 60 == 0:
				await runner.process_frame
				if games[0].state_hash() != games[2].state_hash() or games[1].state_hash() != games[2].state_hash():
					fail("look: %s: drawing it changes the game at frame %d" % [stage, n])
					break
		for field in fields:
			field.queue_free()
		print("  ok ", stage)
