extends Node2D
class_name StagePlayer

# Plays a stage: loads the stage script, runs the game, draws it in the game
# screen (frame, field, score panel). Attach to a Node2D in a scene (e.g.
# stage_player.tscn) and set the stage in the inspector; one chosen in the menu
# (chosen_stage) is played instead, from its beginning. test.gd still works
# for testing a single spell card.
# Pause: Esc, F8 or the pause action (p1_pause). It only pauses: the game
# and its sounds stop, a dim veil and PAUSED go over the field.
# While paused, or once it's over (game over, stage clear, or it couldn't be
# loaded): R plays the stage again, with the edits made to its files, Q goes
# back to the menu.
# Music: the scripts choose it (play_music), or set `music` in the inspector to
# have one from the start. Looped, paused with the game.

const MENU := "res://scenes/menu.tscn"
const CHOICES := "R: play again    Q: menu"
const CHOICES_Y := 250.0   # px from the field's top, under PAUSED and GAME OVER

# Stage settings
@export_file("*.ir5f", "*.txt") var stage_path := "res://ecl/stages/feature_demo.ir5f"   # e.g. "res://ecl/stages/my_stage.txt"
@export_range(0, 3) var level := 1          # difficulty, $LVL in scripts
@export var random_seed := 12345
@export var character := Character.DEFAULT_ID   # the character's file in res://character/, without .json
@export var shot_type := 0                       # which of its shot_types, from 0
@export var start_section := ""              # start at this section("...") of the stage, "" = its beginning
@export var full_power := false              # start at full power (the boss fight tests)
@export var music: AudioStream               # played from the start, until the script plays another
@export_range(-40.0, 6.0) var music_volume_db := -8.0

static var chosen_stage := ""   # the stage chosen in the menu, "" = stage_path

var game: GameState
var screen: GameScreen
var sfx: SoundPlayer
var hud: Label
var prefix := "p1_"
var finished := false
var failed := false
var paused := false
var pause_veil: ColorRect   # over the field while paused, with PAUSED on it
var music_player: MusicPlayer
var choices: Label         # what the keys do while paused, or once it's over

# Starts the stage
func _ready() -> void:
	if chosen_stage != "":
		stage_path = chosen_stage
		start_section = ""   # it's one of the inspector's stage
	ECLScripts.clear()   # compile again: R picks up edits to the files
	game = GameState.new(random_seed, PlayerState.new(Character.load_id(character, shot_type)))
	game.enemies.level = level
	if full_power:
		game.player.power = PlayerState.MAX_POWER
	screen = GameScreen.new(game, FieldRenderer.for_game(game))
	add_child(screen)
	sfx = SoundPlayer.new()
	add_child(sfx)

	# Over the field (and its darkness): STAGE CLEAR or a load error
	hud = Label.new()
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.size = Vector2(GameBoard.FIELD_WIDTH / float(GameBoard.UNIT) - 8, 40)
	hud.position = Vector2(0, 12)
	hud.add_theme_font_override("font", UiFont.font())
	hud.add_theme_font_size_override("font_size", UiFont.SMALL)
	hud.add_theme_constant_override("outline_size", 4)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	screen.field_overlay.add_child(hud)

	pause_veil = ColorRect.new()
	pause_veil.color = Color(0, 0, 0, 0.45)
	pause_veil.size = Vector2(ScreenLayout.FIELD_SIZE)
	pause_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pause_text := Label.new()
	pause_text.text = "PAUSED"
	pause_text.size = pause_veil.size
	pause_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pause_text.add_theme_font_override("font", UiFont.font())
	pause_text.add_theme_font_size_override("font_size", UiFont.LARGE)
	pause_text.add_theme_constant_override("outline_size", 6)
	pause_text.add_theme_color_override("font_outline_color", Color.BLACK)
	pause_veil.add_child(pause_text)
	pause_veil.visible = false
	screen.field_overlay.add_child(pause_veil)

	choices = Label.new()
	choices.text = CHOICES
	choices.add_theme_font_override("font", UiFont.font())
	choices.add_theme_font_size_override("font_size", UiFont.SMALL)
	var back := StyleBoxFlat.new()   # dark: it reads over a bubble
	back.bg_color = ScriptErrors.BACK
	back.set_content_margin_all(6)
	choices.add_theme_stylebox_override("normal", back)
	choices.reset_size()
	choices.position = Vector2(roundf((pause_veil.size.x - choices.size.x) / 2.0), CHOICES_Y)
	choices.visible = false
	screen.field_overlay.add_child(choices)

	music_player = MusicPlayer.new()
	music_player.volume_db = music_volume_db
	add_child(music_player)
	if music != null:
		music_player.play_stream(music)

	screen.field_overlay.add_child(ScriptErrors.new())
	if game.enemies.start_stage(stage_path):
		if start_section != "" and not game.skip_to(start_section):
			failed = true
	else:
		push_error("Could not load the stage %s (see the errors above)" % stage_path)
		failed = true
		# An exported game hides push_error: say it on screen instead of an empty field
		if not OS.has_feature("editor"):
			OS.alert("Could not load the stage %s.\nIf this is an exported game, check that ecl/stages/*.txt and *.ir5f are in the export preset's include_filter." % stage_path, "Stage missing")

# Handles the pause keys
func _unhandled_input(event: InputEvent) -> void:
	var pause_key: bool = event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_F8)
	if pause_key or (InputMap.has_action(prefix + "pause") and event.is_action_pressed(prefix + "pause")):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif choices.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			get_tree().reload_current_scene()
		elif event.keycode == KEY_Q:
			get_tree().change_scene_to_file(MENU)

# Test for a game with nothing left to play
func is_over() -> bool:
	return failed or finished or not game.player.is_playing()

# Pauses
func toggle_pause() -> void:
	paused = not paused
	pause_veil.visible = paused
	choices.visible = paused or is_over()
	sfx.set_paused(paused)
	music_player.set_paused(paused)

# Simulates and draws one frame
func _physics_process(_delta: float) -> void:
	if paused:
		return
	game.step(PlayerInput.read(prefix))
	sfx.play(game.enemies.sounds, game.enemies.sound_settings)
	music_player.follow(game.enemies)
	if not failed and not finished and game.enemies.stage_finished():
		finished = true
	screen.refresh()
	update_hud()

# Updates the overlay text
func update_hud() -> void:
	choices.visible = paused or is_over()
	if failed:
		hud.text = "Stage failed to load"
	elif finished:
		hud.text = "STAGE CLEAR"
	else:
		hud.text = ""   # the timer and the card's name: drawn by GameScreen
