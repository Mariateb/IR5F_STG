extends Node2D
class_name SpellTest

# ---------------------------------------------------------------------------
# Spell card test scene: plays one card from the cards folder, or one pattern
# of the installed packs (after the cards, over and over), on a boss, with
# everything you want while testing one. Choose it in the menu, or open
# spell_test.tscn and run it (F6).
#
#   F1           show / hide these keys
#   F2 / F3      previous / next card or pattern
#   F4           restart the card, reloading it from disk (edit, save, F4)
#   F5           background: plain color / corridor / the demo stage's show
#   F6           bullets simulated by BulletCore (C++) or GDScript
#   F7           difficulty ($LVL) 0 to 3
#   pause        (p1_pause, or F8) pause and resume
#   render       (p1_render, or F9) render mode: new look / antialias only /
#                merged cores only / old look
#   F10          lives: infinite (dying costs nothing) / invincible (nothing
#                hits: no death clears, for profiling) / normal (game over)
#   F11          show hitboxes: a red circle on every bullet, enemy and the player
#   S            save a replay of the card, from its start (Replay). F7 and F10
#                restart it: a replay has one difficulty and one lives setting
#   Esc          back to the menu
# The player moves, shoots and bombs with its usual actions (p1_...).
#
# The HUD (the FPS is GameScreen's, bottom right): how long one game frame takes to simulate, bullets, lasers and
# enemies, the settings, the card and its timer, and the latest values of the
# script's print(...).
# ---------------------------------------------------------------------------

const CARDS_DIR := "res://ecl/cards"
const STRESS_TESTS := ["res://tests/cards/stress_test.txt", "res://tests/cards/stress_test_2.ir5f"]
const PRINT_LINES := 8    # how many print(...) are shown
const START_CARD := ""    # the card shown first with F6 ("" = the first in the folder)
const DEMO_STAGE := "res://ecl/stages/pillar_hall.ir5f"   # F5's third background, if that stage exists
const START_POWER := PlayerState.MAX_POWER   # the player starts every card at full power

enum Background { PLAIN, CORRIDOR, DEMO_STAGE_SHOW }
const BACKGROUND_NAMES := ["plain", "corridor", "demo stage"]
# [name, antialias, merged cores]
const RENDER_MODES := [
	["new look", true, true],
	["antialias only", true, false],
	["merged cores only", false, true],
	["old look", false, false],
]

static var chosen_card := ""   # the card chosen in the menu, then the one being tested

var game: GameState
var field: FieldRenderer
var screen: GameScreen
var sfx: SoundPlayer
var music_player: MusicPlayer
var hud: Label
var help: Label
var errors: ScriptErrors
var prefix := "p1_"

var cards := PackedStringArray()   # paths; a pack's pattern: res://ecl/packs/petals#Flower
var printed := {}                  # number of a print(...) -> its latest text
var card := 0
var card_ok := false
var replay: Replay                 # the card being played, S saves it
var saved := ""                    # what S did
var background := Background.CORRIDOR
var render_mode := 0
var use_core := BulletManager.HAS_CORE
var level := 0
var paused := false
var character := Character.DEFAULT_ID   # F12: the character played (its file in res://character/)
var shot_type := 0                      # F12: and its shot type
var infinite_lives := true   # F10
var invincible := false      # F10 (kept across restarts)
var show_hitboxes := false   # F11 (kept across restarts)
var hi_score := 0
var record := RunRecord.new()   # the tries, for the menu's list (Scores)
var sim_ms := 0.0          # simulation time of one frame, smoothed

# Every card: the files of ecl/cards, the packs' patterns and cards, the stress tests
static func list_cards() -> PackedStringArray:
	var found := PackedStringArray()
	var folder := ScriptFolder.find(CARDS_DIR)   # next to the exe, in an exported game
	for f in DirAccess.get_files_at(folder):
		if ECLParser.is_script_file(f):
			found.append(folder + "/" + f)
	found.sort()
	for pack in StgCompiler.list_packs():
		for pattern in StgCompiler.pack_classes(pack, StgLibrary.PATTERNS + StgLibrary.ATTACKS):
			found.append("%s/%s#%s" % [ScriptFolder.packs(), pack, pattern])
	for test in STRESS_TESTS:   # last: for profiling, not examples
		if FileAccess.file_exists(test):
			found.append(test)
	return found

# Starts the card tester
func _ready() -> void:
	Options.start()
	cards = list_cards()
	card = maxi(0, cards.find(chosen_card if chosen_card != "" else ScriptFolder.find(CARDS_DIR) + "/" + START_CARD))

	sfx = SoundPlayer.new()
	add_child(sfx)
	music_player = MusicPlayer.new()
	add_child(music_player)
	# In the panel's logo box, out of the field: the HUD, then the keys
	var box := ScreenLayout.info_box()
	var shade := ColorRect.new()   # dark backing, so the text reads over the screen art
	shade.color = GameScreen.PANEL_SHADE
	shade.position = Vector2(box.position)
	shade.size = Vector2(box.size)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	# Small debug text: everything fits in the box
	var column := VBoxContainer.new()
	column.position = Vector2(box.position) + Vector2(6, 6)
	column.scale = Vector2.ONE * GameScreen.DEBUG_TEXT_SCALE
	column.size = (Vector2(box.size) - Vector2(12, 12)) / GameScreen.DEBUG_TEXT_SCALE
	column.clip_contents = true
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	hud = make_label(UiFont.SMALL)
	column.add_child(hud)
	errors = ScriptErrors.new()
	errors.position += Vector2(ScreenLayout.FIELD_SIZE.x * 0.04, 0)
	add_child(errors)
	help = make_label(UiFont.SMALL)
	help.text = "\n".join([
		"F1  hide these keys",
		"F2 / F3  previous / next card or pattern",
		"F4  restart (reloads the card)",
		"F5  background     F6  C++ / GDScript",
		"F7  difficulty (restarts)     S  save a replay",
		"F8 / pause  pause     F9 / render  render mode",
		"F10  lives: infinite / invincible / normal (restarts)",
		"F11  show hitboxes     F12  character / shot type",
		"Esc  back to the menu",
	])
	column.add_child(help)
	apply_render_mode()
	start()

# Makes a label
func make_label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiFont.font())
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # the info box is narrow
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	return label

func _exit_tree() -> void:
	keep_tries()

# Adds up the tries of the card being left
func keep_tries() -> void:
	if not card_ok or replay.never_hit:
		return
	record.leave(game)
	Scores.add_spell(replay.script_path, record)

# Restarts the card, reloaded from disk
func start() -> void:
	keep_tries()
	record = RunRecord.new()
	record.is_stage = false
	if screen != null:
		hi_score = screen.hi_score
		remove_child(screen)   # now: nothing of it is drawn once its scripts are forgotten
		screen.queue_free()
	saved = ""
	replay = Replay.new()
	replay.is_card = true
	replay.script_path = cards[card] if not cards.is_empty() else ""
	if background == Background.DEMO_STAGE_SHOW and FileAccess.file_exists(ScriptFolder.find(DEMO_STAGE)):
		replay.show_stage = DEMO_STAGE
	replay.level = level
	replay.character = character
	replay.shot_type = shot_type
	replay.power = START_POWER
	replay.infinite_lives = infinite_lives
	replay.never_hit = invincible
	game = replay.make_game()   # compiles again: picks up edits to the files (and their USE files)
	game.bullets.use_core = use_core
	field = FieldRenderer.for_game(game, background != Background.PLAIN)
	field.show_hitboxes = show_hitboxes
	screen = GameScreen.new(game, field)
	screen.hi_score = hi_score
	add_child(screen)
	move_child(screen, 0)   # under the HUD

	card_ok = false
	printed.clear()
	errors.clear_errors()
	if cards.is_empty():
		return
	chosen_card = cards[card]   # Esc: the menu opens on it
	if not replay.start_script(game):
		return   # the errors are in the Output panel
	card_ok = true
	screen.refresh()

# Applies the render look
func apply_render_mode() -> void:
	RenderSettings.shared.antialias = RENDER_MODES[render_mode][1]
	RenderSettings.shared.merged_cores = RENDER_MODES[render_mode][2]

# Test for an input action
func is_action(event: InputEvent, action: String) -> bool:
	return InputMap.has_action(prefix + action) and event.is_action_pressed(prefix + action)

# Handles the F keys
func _unhandled_input(event: InputEvent) -> void:
	if is_action(event, "pause"):
		toggle_pause()
	elif is_action(event, "render") and not Options.is_game_key(event):
		next_render_mode()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_tree().change_scene_to_file(StagePlayer.MENU)
				return
			KEY_F1:
				help.visible = not help.visible
			KEY_F2, KEY_F3:
				if not cards.is_empty():
					card = posmod(card + (1 if event.keycode == KEY_F3 else -1), cards.size())
					start()
			KEY_F4:
				start()
			KEY_F5:
				background = (background + 1) % Background.size()
				start()
			KEY_F6:
				use_core = not use_core and BulletManager.HAS_CORE
				game.bullets.use_core = use_core
			KEY_F7:
				level = (level + 1) % 4
				start()
			KEY_F8:
				toggle_pause()        # the same as the pause action
			KEY_F9:
				next_render_mode()    # the same as the render action
			KEY_F10:
				# infinite -> invincible -> normal -> infinite
				if invincible:
					invincible = false
					infinite_lives = false
				elif infinite_lives:
					invincible = true
				else:
					infinite_lives = true
				start()
			KEY_S when not Options.is_game_key(event):
				var path := replay.save(game) if card_ok else ""
				saved = "replay saved: " + path.get_file().get_basename() if path != "" else "replay not saved: " + (replay.error if card_ok else "the card has mistakes")
			KEY_F11:
				show_hitboxes = not show_hitboxes
				field.show_hitboxes = show_hitboxes
			KEY_F12:
				# every shot type of every character, in turn
				var choices := Character.list_choices()
				if not choices.is_empty():
					var next: Array = choices[(choices.find([character, shot_type]) + 1) % choices.size()]
					character = next[0]
					shot_type = next[1]
					start()
			_:
				return
	else:
		return
	update_hud()

# Pauses
func toggle_pause() -> void:
	paused = not paused
	sfx.set_paused(paused)
	music_player.set_paused(paused)

# Next render look
func next_render_mode() -> void:
	render_mode = (render_mode + 1) % RENDER_MODES.size()
	apply_render_mode()

# Simulates and draws one frame
func _physics_process(_delta: float) -> void:
	if not paused:
		var t := Time.get_ticks_usec()
		var input := PlayerInput.read(prefix)
		game.step(input)
		sim_ms = lerpf(sim_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.1)
		if card_ok:
			replay.add(input, game)
			record.follow(game)
		for p in game.enemies.prints:
			printed[p[0]] = p[1]
		sfx.play(game.enemies.sounds, game.enemies.sound_settings)
		music_player.follow(game.enemies)
		screen.refresh()
	update_hud()

# The card's file, or Petals.Flower and the pack's author
func card_name() -> String:
	if not cards[card].contains("#"):
		return cards[card].get_file()
	var info := StgCompiler.pack_info(cards[card].get_slice("#", 0).get_file())
	return "%s.%s by %s" % [info.get("name", ""), cards[card].get_slice("#", 1), info.get("author", "?")]

# Updates the HUD
func update_hud() -> void:
	var e := game.enemies
	var enemies := 0
	for i in GameBoard.MAX_ENEMIES:
		if e.is_used[i] and not e.is_stage[i]:
			enemies += 1
	var lines := PackedStringArray()
	lines.append("%s   sim %.2f ms" % ["PAUSED" if paused else "", sim_ms])   # FPS: GameScreen, bottom right
	lines.append("%d bullets   %d lasers   %d enemies" % [game.bullets.is_used.count(1), game.lasers.is_used.count(1), enemies])
	lines.append("render: %s   bullets: %s" % [RENDER_MODES[render_mode][0],
			"C++" if use_core else ("GDScript" if BulletManager.HAS_CORE else "GDScript (no BulletCore)")])
	lines.append("background: %s   difficulty %d   lives: %s" % [BACKGROUND_NAMES[background], level, "invincible" if invincible else ("infinite" if infinite_lives else "normal")])
	var c := game.player.character
	lines.append("character: %s%s" % [c.name, (" (%s)" % c.shot_type) if c.shot_type != "" else ""])
	if cards.is_empty():
		lines.append("no cards in " + CARDS_DIR)
	else:
		lines.append("%s  (%d/%d)" % [card_name(), card + 1, cards.size()])
		if not card_ok:
			lines.append("does not compile: fix it, then F4")
		elif e.spell_active.has(1):
			for k in EnemyState.MAX_CARDS:
				if e.spell_active[k]:
					lines.append(e.spell_name[k] + ("   %.2f" % (e.spell_timer[k] / 60.0) if e.spell_frames[k] > 0 else ""))
		elif enemies == 0:
			lines.append("finished: F4 to play it again")
		if not game.player.is_playing():
			lines.append("game over: F4 to try again")
	if saved != "":
		lines.append(saved)
	for number in printed.keys().slice(-PRINT_LINES):
		lines.append("> " + printed[number])
	hud.text = "\n".join(lines).strip_edges(true, false)
